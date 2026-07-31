"""
Regenerate seed-data/sample_orders.parquet.

The raw zone must contain a *valid* Parquet file before the pipeline runs — a
zero-byte placeholder satisfies the S3KeySensor but makes spark.read.parquet()
fail on the footer read. Run this only if you want to change the sample data;
the generated file is committed to the repo so the lab works without Python.

    python scripts/generate_seed_data.py
"""
from pathlib import Path

import pandas as pd

OUT = Path(__file__).resolve().parent.parent / "seed-data" / "sample_orders.parquet"

# 12 orders. Row ids 3 and 7 are duplicated so dropDuplicates(["id"]) has
# something to remove, and one all-null row exercises na.drop(how="all").
rows = [
    {"id": 1, "customer_id": "C-1001", "order_date": "2024-01-02", "amount": 129.99, "region": "us-east"},
    {"id": 2, "customer_id": "C-1002", "order_date": "2024-01-02", "amount": 45.50, "region": "us-west"},
    {"id": 3, "customer_id": "C-1003", "order_date": "2024-01-03", "amount": 310.00, "region": "eu-central"},
    {"id": 3, "customer_id": "C-1003", "order_date": "2024-01-03", "amount": 310.00, "region": "eu-central"},
    {"id": 4, "customer_id": "C-1004", "order_date": "2024-01-04", "amount": 79.95, "region": "us-east"},
    {"id": 5, "customer_id": "C-1005", "order_date": "2024-01-05", "amount": 1240.00, "region": "ap-south"},
    {"id": 6, "customer_id": "C-1006", "order_date": "2024-01-05", "amount": 15.25, "region": "us-west"},
    {"id": 7, "customer_id": "C-1007", "order_date": "2024-01-06", "amount": 660.10, "region": "eu-central"},
    {"id": 7, "customer_id": "C-1007", "order_date": "2024-01-06", "amount": 660.10, "region": "eu-central"},
    {"id": 8, "customer_id": "C-1008", "order_date": "2024-01-07", "amount": 88.00, "region": "us-east"},
    {"id": 9, "customer_id": "C-1009", "order_date": "2024-01-08", "amount": 402.75, "region": "ap-south"},
    {"id": None, "customer_id": None, "order_date": None, "amount": None, "region": None},
]

df = pd.DataFrame(rows)
df["order_date"] = pd.to_datetime(df["order_date"])

OUT.parent.mkdir(parents=True, exist_ok=True)
df.to_parquet(OUT, engine="pyarrow", index=False, compression="snappy")

print(f"Wrote {OUT} — {len(df)} rows, {OUT.stat().st_size} bytes")
print("Expected after ETL: 10 rows (2 duplicate ids + 1 all-null row removed)")
