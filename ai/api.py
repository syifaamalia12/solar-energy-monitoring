
# ============================================================
# SOLAR ENERGY MONITORING & PREDICTION
# FastAPI - Multiple Linear Regression
# ============================================================

# 1. IMPORT LIBRARY
import math
import os
from datetime import date, timedelta
from pathlib import Path
from typing import Literal

import httpx
import joblib
import pandas as pd
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, ConfigDict, Field


# ============================================================
# KONFIGURASI DAN MEMUAT MODEL AI
# ============================================================

BASE_DIR = Path(__file__).resolve().parent
MODEL_PATH = BASE_DIR / "models" / "solar_linear_regression.joblib"

# Memuat model hasil training Google Colab
model_data = joblib.load(MODEL_PATH)

model = model_data["model"]
features = model_data["features"]


# ============================================================
# INISIALISASI FASTAPI
# ============================================================

app = FastAPI(
    title="Solar Energy AI API",
    description=(
        "API prediksi energi panel surya menggunakan "
        "Multiple Linear Regression"
    ),
    version="1.0.0"
)


# ============================================================
# SKEMA INPUT PREDIKSI
# ============================================================

# Input prediksi manual
class PredictionInput(BaseModel):
    model_config = ConfigDict(allow_inf_nan=False)

    device_id: str = Field(min_length=1)
    prediction_date: date
    lag_1: float = Field(ge=0)
    avg_7: float = Field(ge=0)


# Input prediksi otomatis
class AutoPredictionInput(BaseModel):
    device_id: Literal["solar-001"]
    prediction_date: date


# ============================================================
# ENDPOINT HEALTH CHECK
# GET /health
# ============================================================

@app.get("/health")
def health():
    return {
        "status": "success",
        "service": "solar-energy-ai",
        "model_loaded": True
    }


# ============================================================
# ENDPOINT INFORMASI MODEL
# GET /api/v1/ai/model-info
# ============================================================

@app.get("/api/v1/ai/model-info")
def model_info():
    return {
        "model_name": "Multiple Linear Regression",
        "features": features,
        "jumlah_sampel_training": (
            model_data["jumlah_sampel_training"]
        ),
        "tanggal_training_terakhir": (
            model_data["tanggal_training_terakhir"]
        )
    }


# ============================================================
# ENDPOINT PREDIKSI MANUAL
# POST /api/v1/ai/predict
# ============================================================

@app.post("/api/v1/ai/predict")
def predict(data: PredictionInput):

    # Membuat input berdasarkan empat fitur AI
    input_model = pd.DataFrame([{
        "lag_1": data.lag_1,
        "avg_7": data.avg_7,
        "day_of_week": data.prediction_date.weekday(),
        "month": data.prediction_date.month
    }])[features]

    # Menjalankan model Linear Regression
    hasil = model.predict(input_model)

    # Memastikan prediksi tidak negatif
    prediksi_wh = max(0.0, float(hasil[0]))

    # Mengembalikan hasil prediksi
    return {
        "status": "success",
        "device_id": data.device_id,
        "prediction_date": str(data.prediction_date),
        "predicted_energy_wh": round(prediksi_wh, 6),
        "model_name": "Multiple Linear Regression"
    }


# ============================================================
# ENDPOINT PREDIKSI OTOMATIS
# POST /api/v1/ai/predict-auto
# ============================================================

@app.post("/api/v1/ai/predict-auto")
def predict_auto(data: AutoPredictionInput):

    # --------------------------------------------------------
    # Membaca URL Cloudflare Workers
    # --------------------------------------------------------

    base_url = os.getenv(
        "SOLAR_WORKER_BASE_URL", ""
    ).rstrip("/")

    if not base_url.startswith("https://"):
        raise HTTPException(
            status_code=503,
            detail="URL Cloudflare Worker belum dikonfigurasi"
        )

    # --------------------------------------------------------
    # Menentukan periode historis tujuh hari
    # --------------------------------------------------------

    tanggal_akhir = data.prediction_date - timedelta(days=1)
    tanggal_awal = data.prediction_date - timedelta(days=7)

    # --------------------------------------------------------
    # Mengambil data harian dari Cloudflare Workers
    # --------------------------------------------------------

    try:
        response = httpx.get(
            f"{base_url}/api/v1/monitoring/daily-history",
            params={
                "device_id": data.device_id,
                "start_date": str(tanggal_awal),
                "end_date": str(tanggal_akhir)
            },
            timeout=15.0
        )

        response.raise_for_status()
        hasil_api = response.json()

    except (httpx.HTTPError, ValueError) as exc:
        raise HTTPException(
            status_code=502,
            detail=(
                "Gagal mengambil data dari Cloudflare Workers"
            )
        ) from exc

    # --------------------------------------------------------
    # Memvalidasi identitas dan zona waktu
    # --------------------------------------------------------

    if (
        not isinstance(hasil_api, dict)
        or hasil_api.get("device_id") != data.device_id
        or hasil_api.get("timezone") != "Asia/Jakarta"
    ):
        raise HTTPException(
            status_code=502,
            detail="Respons data historis tidak sesuai"
        )

    # --------------------------------------------------------
    # Memeriksa kelengkapan tujuh tanggal
    # --------------------------------------------------------

    data_harian = hasil_api.get("data")

    tanggal_diharapkan = [
        str(tanggal_awal + timedelta(days=i))
        for i in range(7)
    ]

    if (
        not isinstance(data_harian, list)
        or len(data_harian) != 7
        or not all(
            isinstance(row, dict)
            for row in data_harian
        )
        or [
            row.get("date") for row in data_harian
        ] != tanggal_diharapkan
    ):
        raise HTTPException(
            status_code=422,
            detail="Data historis tujuh hari belum lengkap"
        )

    # --------------------------------------------------------
    # Memvalidasi jumlah data dan energi
    # --------------------------------------------------------

    energi_harian = []

    for row in data_harian:
        jumlah = row.get("reading_count")
        energi = row.get("total_energy_wh")

        if (
            type(jumlah) is not int
            or jumlah < 1300
            or type(energi) not in (int, float)
            or not math.isfinite(energi)
            or energi < 0
        ):
            raise HTTPException(
                status_code=422,
                detail=(
                    f"Data tanggal {row['date']} "
                    "belum memadai"
                )
            )

        energi_harian.append(float(energi))

    # --------------------------------------------------------
    # Menghitung fitur historis
    # --------------------------------------------------------

    # Energi satu hari sebelumnya
    lag_1 = energi_harian[-1]

    # Rata-rata energi tujuh hari sebelumnya
    avg_7 = sum(energi_harian) / 7

    # --------------------------------------------------------
    # Menyiapkan empat fitur model
    # --------------------------------------------------------

    input_model = pd.DataFrame([{
        "lag_1": lag_1,
        "avg_7": avg_7,
        "day_of_week": data.prediction_date.weekday(),
        "month": data.prediction_date.month
    }])[features]

    # --------------------------------------------------------
    # Menjalankan prediksi energi
    # --------------------------------------------------------

    hasil = model.predict(input_model)

    prediksi_wh = max(0.0, float(hasil[0]))

    # --------------------------------------------------------
    # Mengembalikan hasil prediksi
    # --------------------------------------------------------

    return {
        "status": "success",
        "device_id": data.device_id,
        "prediction_date": str(data.prediction_date),
        "lag_1": round(lag_1, 9),
        "avg_7": round(avg_7, 9),
        "predicted_energy_wh": round(prediksi_wh, 6),
        "model_name": "Multiple Linear Regression"
    }
