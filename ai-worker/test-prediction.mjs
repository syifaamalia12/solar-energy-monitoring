
/**
 * ============================================================
 * SOLAR ENERGY MONITORING & PREDICTION
 * Pengujian Model Linear Regression JavaScript
 * ============================================================
 */

import { readFileSync } from "node:fs";
import { predictEnergy } from "./src/predictor.js";

// 1. Membaca parameter model hasil training
const model = JSON.parse(
    readFileSync(
        new URL("./model.json", import.meta.url),
        "utf8"
    )
);

// 2. Menyiapkan data historis asli
// Prediksi untuk tanggal 30 November 2026
const input = {
    lag_1: 0.14381271,
    avg_7: 0.146871789,
    day_of_week: 0,
    month: 11
};

// 3. Menjalankan prediksi menggunakan JavaScript
const hasilPrediksi = predictEnergy(model, input);

// 4. Menentukan hasil referensi dari FastAPI
const hasilFastAPI = 0.148599;

// 5. Menampilkan hasil pengujian
console.log("==================================");
console.log("PENGUJIAN LINEAR REGRESSION");
console.log("==================================");

console.log("Model:", model.model_name);
console.log("Tanggal prediksi: 2026-11-30");

console.log(
    "Prediksi JavaScript:",
    hasilPrediksi.toFixed(6),
    "Wh"
);

console.log(
    "Prediksi FastAPI:",
    hasilFastAPI.toFixed(6),
    "Wh"
);

// 6. Membandingkan hasil hingga 6 desimal
if (
    Number(hasilPrediksi.toFixed(6)) !== hasilFastAPI
) {
    throw new Error(
        "Prediksi JavaScript tidak sesuai dengan FastAPI"
    );
}

// 7. Menampilkan status pengujian
console.log("==================================");
console.log("HASIL: BERHASIL");
console.log("Prediksi JavaScript sesuai FastAPI");
console.log("==================================");
