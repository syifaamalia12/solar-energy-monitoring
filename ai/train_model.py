
from pathlib import Path

import joblib
import numpy as np
import pandas as pd

from sklearn.linear_model import LinearRegression
from sklearn.metrics import mean_absolute_error, mean_squared_error

BASE_DIR = Path(__file__).resolve().parent
FILE_DATA = BASE_DIR / "data" / "sensor_readings.csv"
FILE_MODEL = BASE_DIR / "models" / "linear_regression.joblib"

# 1. Membaca data sensor asli
df = pd.read_csv(FILE_DATA)

df = df[df["device_id"] == "solar-001"].copy()

df["timestamp_wib"] = pd.to_datetime(
    df["timestamp"],
    utc=True,
    errors="coerce"
).dt.tz_convert("Asia/Jakarta")

df["energy_wh"] = pd.to_numeric(
    df["energy_wh"],
    errors="coerce"
)

# 2. Membersihkan data
df = df.dropna(
    subset=["reading_id", "timestamp_wib", "energy_wh"]
)

df = df[df["energy_wh"] >= 0]
df = df.drop_duplicates(subset=["reading_id"])

df["date"] = pd.to_datetime(
    df["timestamp_wib"].dt.date
)

# 3. Menghitung total energi harian
harian = df.groupby("date", as_index=False).agg(
    energy_wh=("energy_wh", "sum"),
    reading_count=("reading_id", "size"),
    awal=("timestamp_wib", "min"),
    akhir=("timestamp_wib", "max")
)

# 4. Memeriksa kelengkapan hari
menit_awal = harian["awal"].dt.hour * 60 + harian["awal"].dt.minute
menit_akhir = harian["akhir"].dt.hour * 60 + harian["akhir"].dt.minute

harian["lengkap"] = (
    (menit_awal <= 15)
    & (menit_akhir >= 23 * 60 + 45)
    & (harian["reading_count"] >= 1300)
)

print("Hari yang belum lengkap:")
print(
    harian.loc[
        ~harian["lengkap"],
        ["date", "reading_count"]
    ].to_string(index=False)
)

harian.loc[~harian["lengkap"], "energy_wh"] = np.nan

# Mempertahankan urutan kalender
harian = harian.set_index("date").asfreq("D").reset_index()

# 5. Membentuk fitur Linear Regression
harian["lag_1"] = harian["energy_wh"].shift(1)

harian["avg_7"] = (
    harian["energy_wh"]
    .shift(1)
    .rolling(7, min_periods=7)
    .mean()
)

harian["day_of_week"] = harian["date"].dt.dayofweek
harian["month"] = harian["date"].dt.month

features = [
    "lag_1",
    "avg_7",
    "day_of_week",
    "month"
]

dataset = harian.dropna(
    subset=features + ["energy_wh"]
).copy()

if len(dataset) < 10:
    raise ValueError("Dataset belum cukup untuk eksperimen ini.")

# 6. Pembagian training dan testing 80:20
split = int(len(dataset) * 0.8)

X_train = dataset[features].iloc[:split]
X_test = dataset[features].iloc[split:]

y_train = dataset["energy_wh"].iloc[:split]
y_test = dataset["energy_wh"].iloc[split:]

# 7. Training dan evaluasi
model = LinearRegression()
model.fit(X_train, y_train)

predictions = np.maximum(model.predict(X_test), 0)

mae = mean_absolute_error(y_test, predictions)
rmse = np.sqrt(mean_squared_error(y_test, predictions))

baseline_mae = mean_absolute_error(
    y_test, X_test["lag_1"]
)

print("\n=== HASIL EVALUASI DATA SENSOR ASLI ===")
print("Total baris sensor:", len(df))
print("Total sampel AI   :", len(dataset))
print("Data training     :", len(X_train))
print("Data testing      :", len(X_test))
print(f"MAE               : {mae:.6f} Wh")
print(f"RMSE              : {rmse:.6f} Wh")
print(f"MAE baseline      : {baseline_mae:.6f} Wh")

# 8. Training ulang dengan seluruh sampel yang layak
model_akhir = LinearRegression()
model_akhir.fit(dataset[features], dataset["energy_wh"])

FILE_MODEL.parent.mkdir(parents=True, exist_ok=True)

joblib.dump(
    {"model": model_akhir, "features": features},
    FILE_MODEL
)

# 9. Prediksi satu hari setelah data lengkap terakhir
riwayat_lengkap = harian.dropna(subset=["energy_wh"])
hari_terakhir = riwayat_lengkap["date"].max()
target_date = hari_terakhir + pd.Timedelta(days=1)

riwayat_7 = harian.loc[
    harian["date"].between(
        hari_terakhir - pd.Timedelta(days=6),
        hari_terakhir
    ),
    "energy_wh"
]

if len(riwayat_7) == 7 and riwayat_7.notna().all():
    next_input = pd.DataFrame([{
        "lag_1": riwayat_7.iloc[-1],
        "avg_7": riwayat_7.mean(),
        "day_of_week": target_date.dayofweek,
        "month": target_date.month
    }])[features]

    next_prediction = max(
        0,
        float(model_akhir.predict(next_input)[0])
    )

    print("Tanggal prediksi  :", target_date.date())
    print(f"Prediksi energi   : {next_prediction:.6f} Wh")
else:
    print("Prediksi belum tersedia: riwayat 7 hari belum lengkap.")

print("Model tersimpan di:", FILE_MODEL)