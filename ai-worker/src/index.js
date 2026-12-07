
/**
 * ============================================================
 * SOLAR ENERGY MONITORING & PREDICTION
 * Cloudflare AI Worker - Daily Prediction
 * ============================================================
 *
 * Membaca data energi dari D1, menjalankan model
 * Linear Regression, dan menyimpan hasil prediksi.
 */

import model from "../model.json" with { type: "json" };
import { predictEnergy } from "./predictor.js";

// ============================================================
// 1. KONFIGURASI
// ============================================================

const DEVICE_ID = "solar-001";
const TIMEZONE_OFFSET_MS = 7 * 60 * 60 * 1000;
const MIN_READINGS = 1300;


// ============================================================
// 2. FUNGSI TANGGAL
// ============================================================

function tanggalWIB(timestamp) {
    return new Date(
        timestamp + TIMEZONE_OFFSET_MS
    ).toISOString().slice(0, 10);
}

function geserTanggal(tanggal, jumlahHari) {
    const date = new Date(`${tanggal}T00:00:00Z`);

    date.setUTCDate(date.getUTCDate() + jumlahHari);

    return date.toISOString().slice(0, 10);
}

function fiturKalender(tanggal) {
    const date = new Date(`${tanggal}T00:00:00Z`);

    return {
        day_of_week: (date.getUTCDay() + 6) % 7,
        month: date.getUTCMonth() + 1
    };
}


// ============================================================
// 3. MEMERIKSA PREDIKSI YANG SUDAH TERSIMPAN
// ============================================================

async function cekPrediksi(env, tanggalPrediksi) {
    return await env.DB.prepare(`
        SELECT predicted_energy_wh
        FROM energy_predictions
        WHERE device_id = ?
          AND prediction_date = ?
    `)
        .bind(DEVICE_ID, tanggalPrediksi)
        .first();
}


// ============================================================
// 4. MENGAMBIL DATA ENERGI TUJUH HARI
// ============================================================

async function ambilEnergiHarian(env, awal, akhir) {
    const result = await env.DB.prepare(`
        SELECT
            reading_date AS date,
            COUNT(*) AS reading_count,
            ROUND(SUM(energy_wh), 9) AS total_energy_wh,
            strftime(
                '%H:%M',
                MIN(timestamp_ms) / 1000.0,
                'unixepoch',
                '+7 hours'
            ) AS waktu_pertama,
            strftime(
                '%H:%M',
                MAX(timestamp_ms) / 1000.0,
                'unixepoch',
                '+7 hours'
            ) AS waktu_terakhir
        FROM sensor_readings
        WHERE device_id = ?
          AND reading_date BETWEEN ? AND ?
        GROUP BY reading_date
        ORDER BY reading_date ASC
    `)
        .bind(DEVICE_ID, awal, akhir)
        .all();

    return result.results;
}


// ============================================================
// 5. VALIDASI DATA HISTORIS
// ============================================================

function validasiDataHarian(data, tanggalAwal) {
    if (!Array.isArray(data) || data.length !== 7) {
        throw new Error(
            "Data historis tujuh hari belum lengkap"
        );
    }

    const energiHarian = [];

    for (let i = 0; i < 7; i++) {
        const row = data[i];
        const tanggal = geserTanggal(tanggalAwal, i);

        if (row.date !== tanggal) {
            throw new Error(
                `Data tanggal ${tanggal} tidak ditemukan`
            );
        }

        if (
            !Number.isInteger(row.reading_count) ||
            row.reading_count < MIN_READINGS ||
            !Number.isFinite(row.total_energy_wh) ||
            row.total_energy_wh < 0 ||
            typeof row.waktu_pertama !== "string" ||
            typeof row.waktu_terakhir !== "string" ||
            row.waktu_pertama > "00:15" ||
            row.waktu_terakhir < "23:45"
        ) {
            throw new Error(
                `Data tanggal ${tanggal} belum memadai`
            );
        }

        energiHarian.push(row.total_energy_wh);
    }

    return energiHarian;
}


// ============================================================
// 6. MENYIMPAN HASIL PREDIKSI
// ============================================================

async function simpanPrediksi(
    env,
    tanggalPrediksi,
    energiPrediksi
) {
    const result = await env.DB.prepare(`
        INSERT INTO energy_predictions (
            device_id,
            prediction_date,
            predicted_energy_wh,
            model_name,
            created_at
        )
        VALUES (?, ?, ?, ?, ?)
        ON CONFLICT(device_id, prediction_date)
        DO NOTHING
    `)
        .bind(
            DEVICE_ID,
            tanggalPrediksi,
            energiPrediksi,
            model.model_name,
            new Date().toISOString()
        )
        .run();

    return result.meta.changes > 0;
}


// ============================================================
// 7. PROSES PREDIKSI HARIAN
// ============================================================

async function jalankanPrediksi(env, scheduledTime) {

    // 7.1 Menentukan tanggal berdasarkan WIB
    const tanggalPrediksi = tanggalWIB(scheduledTime);

    console.log("=== SOLAR ENERGY AI WORKER ===");
    console.log("Device:", DEVICE_ID);
    console.log("Tanggal prediksi:", tanggalPrediksi);

    // 7.2 Memeriksa prediksi yang sudah tersedia
    const existing = await cekPrediksi(
        env,
        tanggalPrediksi
    );

    if (existing) {
        console.log(
            "Prediksi sudah tersedia:",
            existing.predicted_energy_wh,
            "Wh"
        );
        return;
    }

    // 7.3 Menentukan tujuh hari sebelumnya
    const tanggalAwal = geserTanggal(
        tanggalPrediksi, -7
    );

    const tanggalAkhir = geserTanggal(
        tanggalPrediksi, -1
    );

    // 7.4 Membaca data dari D1
    const data = await ambilEnergiHarian(
        env,
        tanggalAwal,
        tanggalAkhir
    );

    // 7.5 Memastikan data memadai
    const energiHarian = validasiDataHarian(
        data,
        tanggalAwal
    );

    // 7.6 Menghitung fitur model
    const lag_1 = energiHarian[6];

    const avg_7 = energiHarian.reduce(
        (total, energi) => total + energi, 0
    ) / 7;

    const kalender = fiturKalender(tanggalPrediksi);

    const input = {
        lag_1,
        avg_7,
        day_of_week: kalender.day_of_week,
        month: kalender.month
    };

    // 7.7 Menjalankan Linear Regression
    const hasil = predictEnergy(model, input);

    const prediksiWh = Number(hasil.toFixed(6));

    console.log("Fitur:", JSON.stringify(input));
    console.log("Hasil prediksi:", prediksiWh, "Wh");

    // 7.8 Menyimpan hasil ke D1
    const tersimpan = await simpanPrediksi(
        env,
        tanggalPrediksi,
        prediksiWh
    );

    console.log(
        tersimpan
            ? "Prediksi berhasil disimpan."
            : "Prediksi sudah tersimpan oleh proses lain."
    );
}


// ============================================================
// 8. CLOUDFLARE SCHEDULED HANDLER
// ============================================================


export default {
    async scheduled(controller, env) {
        try {
            await jalankanPrediksi(
                env,
                controller.scheduledTime
            );

        } catch (error) {
            const pesan = error.message || String(error);

            // Data historis belum lengkap
            if (
                pesan.includes("Data historis tujuh hari belum lengkap") ||
                pesan.includes("tidak ditemukan") ||
                pesan.includes("belum memadai")
            ) {
                console.warn(
                    "Prediksi dilewati:", pesan
                );
                return;
            }

            // Kesalahan lainnya tetap dilaporkan
            console.error("AI Worker gagal:", error);
            throw error;
        }
    }
};

