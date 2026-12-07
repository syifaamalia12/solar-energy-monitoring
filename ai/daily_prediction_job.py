import os
import sys
import getpass
from datetime import datetime, timedelta, timezone

import httpx


# ============================================================
# 1. KONFIGURASI LAYANAN
# ============================================================

DEVICE_ID = "solar-001"

WORKER_URL = os.getenv(
    "SOLAR_WORKER_BASE_URL", ""
).rstrip("/")

FASTAPI_URL = "http://127.0.0.1:8000"

WIB = timezone(timedelta(hours=7))


# ============================================================
# 2. MENJALANKAN PREDIKSI HARIAN
# ============================================================

def main():

    tanggal_prediksi = datetime.now(WIB).date().isoformat()
    simpan = "--save" in sys.argv

    print("=== SOLAR ENERGY AI ===")
    print("Device ID:", DEVICE_ID)
    print("Tanggal prediksi:", tanggal_prediksi)

    if not WORKER_URL.startswith("https://"):
        print("ERROR: SOLAR_WORKER_BASE_URL belum diatur")
        return

    try:
        with httpx.Client(timeout=20.0) as client:

            # 2.1 Memeriksa apakah prediksi sudah tersimpan
            cek = client.get(
                f"{WORKER_URL}/api/v1/ai/predictions/history",
                params={
                    "device_id": DEVICE_ID,
                    "start_date": tanggal_prediksi,
                    "end_date": tanggal_prediksi
                }
            )
            cek.raise_for_status()

            data_tersimpan = cek.json()["data"]

            if data_tersimpan:
                print("Prediksi hari ini sudah tersimpan.")
                print(
                    "Energi:",
                    data_tersimpan[0]["predicted_energy_wh"],
                    "Wh"
                )
                print("Tidak membuat data duplikat.")
                return

            # 2.2 Memanggil prediksi otomatis FastAPI
            respons_ai = client.post(
                f"{FASTAPI_URL}/api/v1/ai/predict-auto",
                json={
                    "device_id": DEVICE_ID,
                    "prediction_date": tanggal_prediksi
                }
            )
            respons_ai.raise_for_status()

            hasil_ai = respons_ai.json()

            print(
                "Hasil prediksi:",
                hasil_ai["predicted_energy_wh"],
                "Wh"
            )

            # 2.3 Mode pemeriksaan tanpa menyimpan
            if not simpan:
                print("Mode uji: prediksi tidak disimpan.")
                print("Gunakan --save untuk menyimpan.")
                return

            # 2.4 Mengambil API key secara aman
            ai_key = os.getenv("AI_API_KEY")

            if not ai_key:
                ai_key = getpass.getpass(
                    "Masukkan AI_API_KEY baru: "
                )

            if not ai_key:
                print("ERROR: AI_API_KEY tidak tersedia.")
                return

            # 2.5 Menyiapkan data prediksi
            payload = {
                "device_id": hasil_ai["device_id"],
                "prediction_date": hasil_ai["prediction_date"],
                "predicted_energy_wh": hasil_ai[
                    "predicted_energy_wh"
                ],
                "model_name": hasil_ai["model_name"]
            }

            # 2.6 Menyimpan ke Cloudflare Workers
            respons_simpan = client.post(
                f"{WORKER_URL}/api/v1/ai/predictions",
                headers={"x-api-key": ai_key},
                json=payload
            )

            if respons_simpan.status_code == 409:
                print("Prediksi sudah tersimpan sebelumnya.")
                return

            respons_simpan.raise_for_status()

            print("Prediksi berhasil disimpan ke D1.")

    except (httpx.HTTPError, ValueError, KeyError) as error:
        print("Proses gagal:", error)
        sys.exit(1)


# ============================================================
# 3. MENJALANKAN PROGRAM
# ============================================================

if __name__ == "__main__":
    main()
