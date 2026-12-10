import { ApiError, errorResponse, readJsonRequest } from './api.js';
import { deviceStatus, lastReceivedAt } from './database.js';
import { decode64, encode64, vapidAuthorization, sendWebPush } from './web-push.js';

const DEVICE = 'solar-001';
const fail = (status, code, detail) => { throw new ApiError(status, code, detail); };
function publicKey(env) {
  try { const key = decode64(env.VAPID_PUBLIC_KEY); if (key.length !== 65 || key[0] !== 4) throw new Error(); }
  catch { fail(503, 'PUSH_NOT_CONFIGURED', 'Konfigurasi Web Push belum tersedia'); }
  return env.VAPID_PUBLIC_KEY;
}
export function validatePushEndpoint(endpoint) {
  try {
    if (typeof endpoint !== 'string' || endpoint.length > 2048) throw new Error();
    const url = new URL(endpoint);
    if (url.protocol !== 'https:' || url.username || url.password || url.port || url.hash || url.search) throw new Error();
    const allowed = (url.hostname === 'fcm.googleapis.com' && /^\/fcm\/send\/[^/]+$/.test(url.pathname)) ||
      (url.hostname === 'updates.push.services.mozilla.com' && /^\/wpush\/v[12]\/[^/]+$/.test(url.pathname)) ||
      (url.hostname === 'web.push.apple.com' && /^\/[^/]+$/.test(url.pathname));
    if (!allowed) throw new Error();
    return url.href;
  } catch { fail(422, 'INVALID_PUSH_ENDPOINT', 'URL push service tidak diizinkan'); }
}
async function subscriptionInput(request, allowExpired = false) {
  const data = await readJsonRequest(request);
  if (!data || Array.isArray(data) || typeof data !== 'object' ||
      Object.keys(data).some(key => !['endpoint', 'keys', 'expirationTime'].includes(key))) {
    fail(422, 'INVALID_SUBSCRIPTION', 'Subscription tidak valid');
  }
  const endpoint = validatePushEndpoint(data.endpoint);
  try {
    if (!data.keys || Object.keys(data.keys).some(key => !['p256dh', 'auth'].includes(key))) throw new Error();
    const p256dh = decode64(data.keys.p256dh), auth = decode64(data.keys.auth);
    if (p256dh.length !== 65 || p256dh[0] !== 4 || auth.length !== 16) throw new Error();
    await crypto.subtle.importKey('raw', p256dh, { name: 'ECDH', namedCurve: 'P-256' }, false, []);
  } catch { fail(422, 'INVALID_SUBSCRIPTION_KEYS', 'Kunci subscription tidak valid'); }
  const expiry = data.expirationTime ?? null;
  if (expiry !== null && (!Number.isSafeInteger(expiry) || expiry <= 0 || (!allowExpired && expiry <= Date.now()))) {
    fail(422, 'INVALID_SUBSCRIPTION_EXPIRY', 'Subscription sudah kedaluwarsa atau tidak valid');
  }
  const id = encode64(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(endpoint)));
  return { id, endpoint, p256dh: data.keys.p256dh, auth: data.keys.auth, expiry };
}

export async function handleNotifications(request, env, path, allowedOrigins) {
  const origin = request.headers.get('Origin');
  const methods = path.endsWith('/public-key') ? ['GET'] : ['POST'];
  let response;
  try {
    if (origin && !allowedOrigins.has(origin)) fail(403, 'ORIGIN_DENIED', 'Origin tidak diizinkan');
    if (request.method === 'OPTIONS') {
      const requested = request.headers.get('Access-Control-Request-Method');
      const headers = (request.headers.get('Access-Control-Request-Headers') || '').toLowerCase().split(',').map(h => h.trim()).filter(Boolean);
      if (!origin || !methods.includes(requested) || headers.some(h => !['content-type', 'accept'].includes(h))) {
        fail(403, 'PREFLIGHT_DENIED', 'Preflight tidak diizinkan');
      }
      response = new Response(null, { status: 204 });
    } else {
      if (!methods.includes(request.method)) fail(405, 'METHOD_NOT_ALLOWED', 'Method Not Allowed');
      if (request.method === 'POST' && !origin) fail(403, 'ORIGIN_REQUIRED', 'Origin diperlukan');
      publicKey(env);
      if (request.method === 'GET') {
        response = Response.json({ public_key: env.VAPID_PUBLIC_KEY });
      } else {
        const sub = await subscriptionInput(request, path.endsWith('/unsubscribe'));
        if (path.endsWith('/unsubscribe')) {
          // Endpoint alone is not proof of subscription possession. Never disclose stored keys.
          await env.DB.prepare('DELETE FROM push_subscriptions WHERE id = ? AND p256dh = ? AND auth = ?')
            .bind(sub.id, sub.p256dh, sub.auth).run();
          response = Response.json({ status: 'unsubscribed' });
        } else {
          const result = await env.DB.prepare(`INSERT INTO push_subscriptions
            (id, endpoint, p256dh, auth, expires_at, created_at)
            SELECT ?, ?, ?, ?, ?, ? WHERE (SELECT COUNT(*) FROM push_subscriptions) < 100
              OR EXISTS(SELECT 1 FROM push_subscriptions WHERE id = ?)
            ON CONFLICT(id) DO UPDATE SET expires_at = excluded.expires_at
              WHERE push_subscriptions.p256dh = excluded.p256dh AND push_subscriptions.auth = excluded.auth`)
            .bind(sub.id, sub.endpoint, sub.p256dh, sub.auth, sub.expiry, Date.now(), sub.id).run();
          if (!result.meta.changes) fail(409, 'SUBSCRIPTION_NOT_SAVED', 'Subscription bentrok atau kapasitas prototipe penuh');
          response = Response.json({ status: 'subscribed', device_id: DEVICE });
        }
      }
    }
  } catch (error) { response = errorResponse(error); }
  const headers = new Headers(response.headers);
  headers.set('Cache-Control', 'no-store');
  headers.set('Vary', 'Origin, Access-Control-Request-Method, Access-Control-Request-Headers');
  if (allowedOrigins.has(origin)) {
    headers.set('Access-Control-Allow-Origin', origin);
    headers.set('Access-Control-Allow-Methods', `${methods[0]}, OPTIONS`);
    headers.set('Access-Control-Allow-Headers', 'Content-Type, Accept');
  }
  return new Response(response.body, { status: response.status, headers });
}

export async function checkNotifications(env) {
  publicKey(env);
  let subject;
  try { subject = new URL(env.VAPID_SUBJECT); } catch { throw new Error('VAPID subject unavailable'); }
  if (!['https:', 'mailto:'].includes(subject.protocol)) throw new Error('Invalid VAPID subject');
  // Validate credentials before consuming a status transition or delivery claim.
  const authorization = new Map();
  authorization.set('https://fcm.googleapis.com', await vapidAuthorization('https://fcm.googleapis.com', env));
  const now = Date.now();
  const status = deviceStatus(await lastReceivedAt(env, DEVICE), now);
  await env.DB.batch([
    env.DB.prepare('DELETE FROM push_subscriptions WHERE expires_at IS NOT NULL AND expires_at <= ?').bind(now),
    env.DB.prepare(`INSERT INTO push_device_state(device_id,status,checked_at) VALUES(?,?,?)
      ON CONFLICT(device_id) DO NOTHING`).bind(DEVICE, status.status, now),
    env.DB.prepare(`INSERT INTO push_deliveries(device_id,version,subscription_id,status,last_seen,created_at)
      SELECT d.device_id,d.version+1,s.id,?,?,? FROM push_device_state d CROSS JOIN push_subscriptions s
      WHERE d.device_id = ? AND d.status <> ? AND d.checked_at < ?
      ON CONFLICT(device_id,version,subscription_id) DO NOTHING`)
      .bind(status.status, status.last_seen, now, DEVICE, status.status, now),
    env.DB.prepare(`UPDATE push_device_state SET version=version+CASE WHEN status <> ? THEN 1 ELSE 0 END,
      status=?,checked_at=? WHERE device_id=? AND checked_at < ?`).bind(status.status, status.status, now, DEVICE, now),
    env.DB.prepare("DELETE FROM push_deliveries WHERE created_at < ? AND outcome <> 'pending'").bind(now - 7 * 86400000),
    env.DB.prepare("UPDATE push_deliveries SET outcome='expired' WHERE outcome='pending' AND created_at < ?").bind(now - 180000)
  ]);
  const pending = (await env.DB.prepare(`SELECT d.id,d.device_id,d.version,d.status,d.last_seen,
    s.id AS subscription_id,s.endpoint,s.p256dh,s.auth FROM push_deliveries d
    JOIN push_subscriptions s ON s.id=d.subscription_id WHERE d.outcome='pending' ORDER BY d.id LIMIT 5`).bind().all()).results;
  for (const delivery of pending) {
    // Atomic claim before HTTP: concurrent/repeated invocations cannot send this event twice.
    const claimed = await env.DB.prepare("UPDATE push_deliveries SET outcome='claimed' WHERE id=? AND outcome='pending'")
      .bind(delivery.id).run();
    if (!claimed.meta.changes) continue;
    let outcome = 'uncertain';
    try {
      validatePushEndpoint(delivery.endpoint); // Defense in depth for records inserted outside API.
      const origin = new URL(delivery.endpoint).origin;
      if (!authorization.has(origin)) authorization.set(origin, await vapidAuthorization(delivery.endpoint, env, now));
      const eventId = `${delivery.device_id}:${delivery.version}`;
      const code = await sendWebPush(delivery, { event_id: eventId, device_id: delivery.device_id,
        status: delivery.status, last_seen: delivery.last_seen, reason: 'unknown',
        title: `ESP8266 ${delivery.status === 'online' ? 'Online' : 'Offline'}`,
        body: `Perangkat ${delivery.device_id} berubah menjadi ${delivery.status}.`, tag: eventId }, authorization.get(origin));
      outcome = code >= 200 && code < 300 ? 'sent' : `http_${code}`;
      if (code === 404 || code === 410) {
        await env.DB.prepare('DELETE FROM push_subscriptions WHERE id=? AND p256dh=? AND auth=?')
          .bind(delivery.subscription_id, delivery.p256dh, delivery.auth).run();
      }
    } catch { /* No endpoint, key, payload, or raw provider error is logged. */ }
    await env.DB.prepare('UPDATE push_deliveries SET outcome=? WHERE id=?').bind(outcome, delivery.id).run();
  }
}
