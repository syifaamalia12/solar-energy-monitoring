
import { errorResponse, requirePrototypeDevice } from "./api.js";
import { handlePredictions, verifyAI } from "./predictions.js";
import { readSensorDay, insertSensor, lastReceivedAt, deviceStatus } from "./database.js";
import { handleNotifications, checkNotifications } from "./notifications.js";
import { handleHistory } from "./history.js";

const ZONE = "Asia/Jakarta";

function json(data, status = 200) {
  return Response.json(data, {
    status,
    headers: { "Cache-Control": "no-store" }
  });
}

function validId(value) {
  return typeof value === "string" &&
    /^[A-Za-z0-9_-]{1,120}$/.test(value);
}

function dayJakarta(timestamp) {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone: ZONE,
    year: "numeric",
    month: "2-digit",
    day: "2-digit"
  }).formatToParts(new Date(timestamp));

  const get = type =>
    parts.find(part => part.type === type).value;

  return `${get("year")}-${get("month")}-${get("day")}`;
}

function dateRange(days) {
  const today = dayJakarta(new Date().toISOString());

  const result = [];

  for (let i = days - 1; i >= 0; i--) {
    const date = new Date(`${today}T00:00:00Z`);
    date.setUTCDate(date.getUTCDate() - i);
    result.push(date.toISOString().slice(0, 10));
  }

  return result;
}

function round(value, decimals = 9) {
  return Number(value.toFixed(decimals));
}

async function readDay(env, deviceId, date) {
  const data = await readSensorDay(env, deviceId, date);

  return Object.values(data || {}).filter(row =>
    row &&
    row.device_id === deviceId &&
    typeof row.timestamp === "string" &&
    Number.isFinite(Date.parse(row.timestamp)) &&
    Number.isFinite(row.power_w) &&
    Number.isFinite(row.energy_wh)
  );
}

async function readDays(env, deviceId, dates) {
  // Baca per kelompok agar permintaan tidak berlebihan.
  const rows = [];

  for (let i = 0; i < dates.length; i += 5) {
    const batch = dates.slice(i, i + 5);

    const results = await Promise.all(
      batch.map(date => readDay(env, deviceId, date))
    );

    for (const result of results) rows.push(...result);
  }

  return rows.sort(
    (a, b) => Date.parse(a.timestamp) - Date.parse(b.timestamp)
  );
}

function summarizeDaily(rows) {
  const grouped = new Map();

  for (const row of rows) {
    const date = dayJakarta(row.timestamp);

    const item = grouped.get(date) || {
      date,
      total_energy_wh: 0,
      reading_count: 0,
      sum_power_w: 0,
      max_power_w: 0
    };

    item.total_energy_wh += row.energy_wh;
    item.sum_power_w += row.power_w;
    item.max_power_w = Math.max(item.max_power_w, row.power_w);
    item.reading_count++;

    grouped.set(date, item);
  }

  return [...grouped.values()]
    .map(({ sum_power_w, ...item }) => ({
      ...item,
      total_energy_wh: round(item.total_energy_wh),
      avg_power_w: round(sum_power_w / item.reading_count),
      max_power_w: round(item.max_power_w)
    }))
    .sort((a, b) => a.date.localeCompare(b.date));
}

const api = {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";

    const statusRoute = /^\/api\/v1\/devices\/([^/]+)\/status$/.exec(path);
    if (statusRoute) {
      if (request.method !== "GET") return json({ detail: "Method Not Allowed" }, 405);
      try {
        let deviceId;
        try { deviceId = decodeURIComponent(statusRoute[1]); }
        catch { return json({ detail: "Invalid device_id" }, 422); }
        requirePrototypeDevice(deviceId, env);
        const receivedAt = await lastReceivedAt(env, deviceId);
        return json({ device_id: deviceId, ...deviceStatus(receivedAt), reason: "unknown" });
      } catch (error) { return errorResponse(error); }
    }

    if (["/api/v1/ai/predictions", "/api/v1/ai/predictions/latest", "/api/v1/ai/predictions/history"].includes(path)) {
      return handlePredictions(request, env, path);
    }

    if (path === "/health" && request.method === "GET") {
      return json({
        status: "ok",
        message:
          "Solar Energy Monitoring API berjalan di Cloudflare Workers"
      });
    }

    const endpoints = [
      "/api/v1/monitoring",
      "/api/v1/monitoring/latest",
      "/api/v1/monitoring/history",
      "/api/v1/monitoring/daily-summary",
      "/api/v1/monitoring/daily-history",
      "/api/v1/monitoring/hourly-summary",
      "/api/v1/monitoring/period-summary",
      "/api/v1/ai/dataset"
    ];

    if (!endpoints.includes(path)) {
      return json({ detail: "Not Found" }, 404);
    }

    const expectedMethod =
      path === "/api/v1/monitoring" ? "POST" : "GET";

    if (request.method !== expectedMethod) {
      return json({ detail: "Method Not Allowed" }, 405);
    }

    if (path === "/api/v1/monitoring" && (
      !env.IOT_API_KEY ||
      request.headers.get("x-api-key") !== env.IOT_API_KEY
    )) {
      return json({ detail: "Unauthorized" }, 401);
    }

    try {
      // POST: menyimpan pembacaan sensor
      if (path === "/api/v1/monitoring") {
        let data;

        try {
          data = await request.json();
        } catch {
          return json({ detail: "Invalid JSON" }, 400);
        }

        const {
          reading_id,
          device_id,
          timestamp,
          voltage_v,
          current_a,
          interval_seconds
        } = data || {};

        if (
          !validId(reading_id) ||
          !validId(device_id) ||
          typeof timestamp !== "string" ||
          !/(Z|[+-]\d{2}:\d{2})$/.test(timestamp) ||
          !Number.isFinite(Date.parse(timestamp)) ||
          !Number.isFinite(voltage_v) ||
          voltage_v < 0 ||
          !Number.isFinite(current_a) ||
          current_a < 0 ||
          !Number.isInteger(interval_seconds) ||
          interval_seconds < 1 ||
          interval_seconds > 3600
        ) {
          return json({ detail: "Invalid monitoring data" }, 422);
        }

        const power_w = voltage_v * current_a;
        const energy_wh = power_w * interval_seconds / 3600;

        const date = dayJakarta(timestamp);
        const document_id = `${device_id}_${reading_id}`;

        const saved = await insertSensor(env, {
          reading_id, device_id, timestamp, voltage_v, current_a,
          power_w, energy_wh, interval_seconds
        }, date, document_id);
        if (!saved) return json({ detail: "Reading already exists" }, 409);

        return json({
          status: "saved",
          document_id,
          power_w,
          energy_wh
        });
      }

      const deviceId =
        url.searchParams.get("device_id") || "solar-001";

      if (!validId(deviceId)) {
        return json({ detail: "Invalid device_id" }, 422);
      }

      try {
        if (path === "/api/v1/ai/dataset") {
          await verifyAI(request, env);
        } else {
          requirePrototypeDevice(deviceId, env);
        }
      } catch (error) {
        return errorResponse(error);
      }

      // GET: pembacaan terbaru
      if (path === "/api/v1/monitoring/latest") {
        const dates = dateRange(14).reverse();
        let latest = null;

        for (const date of dates) {
          const rows = await readDay(env, deviceId, date);

          if (rows.length) {
            latest = rows.sort(
              (a, b) =>
                Date.parse(a.timestamp) - Date.parse(b.timestamp)
            ).at(-1);

            break;
          }
        }

        return json({
          device_id: deviceId,
          data: latest
        });
      }

      if (["/api/v1/monitoring/history", "/api/v1/monitoring/daily-summary",
        "/api/v1/monitoring/daily-history", "/api/v1/monitoring/hourly-summary",
        "/api/v1/monitoring/period-summary"].includes(path)) {
        return handleHistory(env, deviceId, path, url.searchParams, dayJakarta(new Date().toISOString()));
      }

      // GET: riwayat energi / dataset AI
      const days = Number(
        url.searchParams.get("days") ||
        (path === "/api/v1/ai/dataset" ? 14 : 30)
      );

      if (
        !Number.isInteger(days) ||
        days < 1 ||
        days > 30
      ) {
        return json(
          { detail: "days must be 1..30" },
          422
        );
      }

      const rows = await readDays(
        env,
        deviceId,
        dateRange(days)
      );

      const dailyData = summarizeDaily(rows);

      if (path === "/api/v1/ai/dataset") {
        return json({
          device_id: deviceId,
          timezone: ZONE,
          target: "next_day_energy_wh",
          count: dailyData.length,
          data: dailyData.map(item => ({
            date: item.date,
            energy_wh: item.total_energy_wh,
            reading_count: item.reading_count
          }))
        });
      }

      return json({
        device_id: deviceId,
        timezone: ZONE,
        count: dailyData.length,
        data: dailyData
      });

    } catch (error) {
      console.error("API_DATABASE_ERROR");

      return json(
        { detail: "Internal server error" },
        500
      );
    }
  }
};

const ALLOWED_WEB_ORIGINS = new Set([
  "https://preview-solar-monitoring.pages.dev",
  "http://localhost:3000"
]);

function withCors(response, origin) {
  const headers = new Headers(response.headers);

  // Respons dapat berbeda berdasarkan Origin.
  headers.append("Vary", "Origin");

  if (ALLOWED_WEB_ORIGINS.has(origin)) {
    headers.set("Access-Control-Allow-Origin", origin);
    headers.set("Access-Control-Allow-Methods", "GET, OPTIONS");
    headers.set("Access-Control-Allow-Headers", "Content-Type, Accept");
  }

  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers
  });
}

export default {
  async scheduled(controller, env, ctx) {
    try { await checkNotifications(env); }
    catch { console.error('PUSH_CRON_FAILED'); }
  },
  async fetch(request, env) {
    const origin = request.headers.get("Origin");
    const path = new URL(request.url).pathname.replace(/\/+$/, '');
    if (['/api/v1/notifications/public-key', '/api/v1/notifications/subscribe', '/api/v1/notifications/unsubscribe'].includes(path)) {
      return handleNotifications(request, env, path, ALLOWED_WEB_ORIGINS);
    }

    // Pemeriksaan izin awal dari browser.
    if (request.method === "OPTIONS") {
      if (!ALLOWED_WEB_ORIGINS.has(origin)) {
        return new Response(null, { status: 403 });
      }

      return withCors(
        new Response(null, { status: 204 }),
        origin
      );
    }

    try {
      // await memastikan respons dari semua handler ikut dibungkus.
      const response = await api.fetch(request, env);
      return withCors(response, origin);
    } catch (error) {
      console.error("API_REQUEST_ERROR");

      return withCors(
        json({ detail: "Internal server error" }, 500),
        origin
      );
    }
  }
};
