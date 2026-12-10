// RFC 8291 aes128gcm and RFC 8292 VAPID using Workers Web Crypto only.
const utf8 = new TextEncoder();
export function encode64(bytes) {
  return btoa(String.fromCharCode(...new Uint8Array(bytes))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}
export function decode64(value) {
  if (typeof value !== 'string' || !/^[A-Za-z0-9_-]+$/.test(value)) throw new Error('Invalid base64url');
  const bytes = Uint8Array.from(atob(value.replace(/-/g, '+').replace(/_/g, '/')), c => c.charCodeAt(0));
  if (encode64(bytes) !== value) throw new Error('Noncanonical base64url');
  return bytes;
}
function concat(...parts) {
  const output = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
  let offset = 0;
  for (const part of parts) { output.set(part, offset); offset += part.length; }
  return output;
}
async function hkdf(secret, salt, info, length) {
  const key = await crypto.subtle.importKey('raw', secret, 'HKDF', false, ['deriveBits']);
  return new Uint8Array(await crypto.subtle.deriveBits({ name: 'HKDF', hash: 'SHA-256', salt, info }, key, length * 8));
}
export async function vapidAuthorization(endpoint, env, now = Date.now()) {
  const publicKey = decode64(env.VAPID_PUBLIC_KEY);
  const privateKey = decode64(env.VAPID_PRIVATE_KEY);
  if (publicKey.length !== 65 || publicKey[0] !== 4 || privateKey.length !== 32) throw new Error('Invalid VAPID configuration');
  const key = await crypto.subtle.importKey('jwk', { kty: 'EC', crv: 'P-256',
    x: encode64(publicKey.slice(1, 33)), y: encode64(publicKey.slice(33)), d: encode64(privateKey) },
    { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']);
  const header = encode64(utf8.encode(JSON.stringify({ typ: 'JWT', alg: 'ES256' })));
  const payload = encode64(utf8.encode(JSON.stringify({ aud: new URL(endpoint).origin,
    exp: Math.floor(now / 1000) + 3600, sub: env.VAPID_SUBJECT })));
  const input = `${header}.${payload}`;
  const signature = await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, utf8.encode(input));
  return `vapid t=${input}.${encode64(signature)}, k=${env.VAPID_PUBLIC_KEY}`;
}
export async function encryptPush(subscription, message) {
  const recipient = decode64(subscription.p256dh);
  const recipientKey = await crypto.subtle.importKey('raw', recipient, { name: 'ECDH', namedCurve: 'P-256' }, false, []);
  const sender = await crypto.subtle.generateKey({ name: 'ECDH', namedCurve: 'P-256' }, true, ['deriveBits']);
  const senderPublic = new Uint8Array(await crypto.subtle.exportKey('raw', sender.publicKey));
  const shared = await crypto.subtle.deriveBits({ name: 'ECDH', public: recipientKey }, sender.privateKey, 256);
  const ikm = await hkdf(shared, decode64(subscription.auth), concat(utf8.encode('WebPush: info\0'), recipient, senderPublic), 32);
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const cek = await hkdf(ikm, salt, utf8.encode('Content-Encoding: aes128gcm\0'), 16);
  const nonce = await hkdf(ikm, salt, utf8.encode('Content-Encoding: nonce\0'), 12);
  const plaintext = utf8.encode(JSON.stringify(message));
  if (plaintext.length > 3000) throw new Error('Push payload too large');
  const key = await crypto.subtle.importKey('raw', cek, 'AES-GCM', false, ['encrypt']);
  const encrypted = await crypto.subtle.encrypt({ name: 'AES-GCM', iv: nonce }, key, concat(plaintext, new Uint8Array([2])));
  // 16-byte salt, 4-byte big-endian record size, 1-byte key length, sender key.
  return concat(salt, new Uint8Array([0, 0, 16, 0, 65]), senderPublic, new Uint8Array(encrypted));
}
export async function sendWebPush(subscription, message, authorization) {
  const body = await encryptPush(subscription, message);
  const response = await fetch(subscription.endpoint, { method: 'POST', redirect: 'error',
    signal: AbortSignal.timeout(10000), headers: { Authorization: authorization,
      TTL: '180', Urgency: 'normal', 'Content-Encoding': 'aes128gcm', 'Content-Type': 'application/octet-stream' }, body });
  // Release the connection even when the provider returns an error body.
  await response.body?.cancel();
  return response.status;
}
