
import csv
import math
import random
from datetime import date, timedelta
from pathlib import Path

random.seed(42)

OUTPUT = Path("data/synthetic_daily_energy.csv")
OUTPUT.parent.mkdir(parents=True, exist_ok=True)

# Simulasi 90 hari sampai kemarin
end_date = date.today() - timedelta(days=1)
start_date = end_date - timedelta(days=89)

rows = []

for i in range(90):
    current_date = start_date + timedelta(days=i)

    # Nilai sintetis untuk pengujian model,
    # BUKAN hasil pengukuran panel surya.
    energy_wh = max(
        0,
        4 + 1.5 * math.sin(i / 6)
        + random.uniform(-1, 1)
    )

    rows.append({
        "date": current_date.isoformat(),
        "energy_wh": round(energy_wh, 4),
        "reading_count": random.randint(1350, 1440)
    })

with OUTPUT.open("w", newline="", encoding="utf-8") as file:
    writer = csv.DictWriter(
        file,
        fieldnames=["date", "energy_wh", "reading_count"]
    )
    writer.writeheader()
    writer.writerows(rows)

print(f"Dataset berhasil dibuat: {OUTPUT}")
print(f"Jumlah data: {len(rows)} hari")
