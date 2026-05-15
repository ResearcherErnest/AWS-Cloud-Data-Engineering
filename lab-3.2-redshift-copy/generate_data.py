#!/usr/bin/env python3
"""
Generate Lab 3.2 sample CSV fixtures using Faker.

Output layout (mirrors S3 prefix structure used by COPY and Spectrum):
  <outdir>/customers/customers.csv   — 3 000 rows  (default)
  <outdir>/orders/orders.csv         — 50 000 rows (default)
  <outdir>/events/events.csv         — 1 000 000 rows (default)

Install:
    pip install -r requirements.txt

Usage:
    python generate_data.py
    python generate_data.py --customers 5000 --orders 100000 --events 2000000
    python generate_data.py --seed 0 --outdir /tmp/lab32
"""

from __future__ import annotations

import argparse
import csv
import random
import sys
from datetime import datetime, timedelta
from pathlib import Path

try:
    from faker import Faker
except ImportError:
    sys.exit("Faker not found. Run: pip install faker")


# ---------------------------------------------------------------------------
# Domain constants
# ---------------------------------------------------------------------------

PRODUCTS = [
    "Basic Plan",
    "Premium Plan",
    "Enterprise Plan",
    "Data Add-on 5GB",
    "Data Add-on 20GB",
    "International Roaming",
    "Device Warranty",
    "Cloud Backup",
    "Priority Support",
    "5G Upgrade",
    "Family Bundle",
    "IoT Connectivity",
]

EVENT_TYPES = [
    "page_view",
    "click_button",
    "scroll",
    "form_submit",
    "video_play",
    "search",
    "logout",
    "login",
]

COUNTRIES = [
    "USA", "Canada", "UK", "Germany", "France",
    "Australia", "Singapore", "Japan", "Brazil",
    "India", "China", "Nigeria", "South Africa", "Mexico",
]

# Write events in chunks to avoid building a 1 M-row list in memory.
_BATCH = 10_000


# ---------------------------------------------------------------------------
# Generators
# ---------------------------------------------------------------------------

def _progress(label: str, done: int, total: int) -> None:
    pct = done * 100 // total
    bar = "#" * (pct // 5) + "-" * (20 - pct // 5)
    print(f"\r  {label}  [{bar}] {done:>10,}/{total:,}  {pct}%", end="", flush=True)


def generate_customers(fake: Faker, n: int, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    start = datetime(2021, 1, 1)
    span  = (datetime(2024, 12, 31) - start).days

    print(f"\n[1/3] customers  ->  {path}")
    with path.open("w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["customer_id", "customer_name", "country", "signup_date", "lifetime_value"])
        for cid in range(1, n + 1):
            signup = start + timedelta(days=random.randint(0, span))
            w.writerow([
                cid,
                fake.name(),
                random.choice(COUNTRIES),
                signup.strftime("%Y-%m-%d"),
                round(random.uniform(50.0, 15_000.0), 2),
            ])
            if cid % 500 == 0 or cid == n:
                _progress("customers", cid, n)
    print(f"\n  wrote {n:,} rows")


def generate_orders(n: int, n_customers: int, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    start = datetime(2021, 6, 1)
    span  = (datetime(2025, 1, 31) - start).days

    print(f"\n[2/3] orders     ->  {path}")
    with path.open("w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["order_id", "customer_id", "product", "amount", "order_date"])
        for oid in range(1001, 1001 + n):
            order_date = start + timedelta(days=random.randint(0, span))
            w.writerow([
                oid,
                random.randint(1, n_customers),
                random.choice(PRODUCTS),
                round(random.uniform(9.99, 999.99), 2),
                order_date.strftime("%Y-%m-%d"),
            ])
            if oid % 5_000 == 0 or oid == 1000 + n:
                _progress("orders   ", oid - 1000, n)
    print(f"\n  wrote {n:,} rows")


def generate_events(n: int, n_customers: int, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    start      = datetime(2023, 1, 1)
    span_secs  = int((datetime(2025, 1, 31) - start).total_seconds())
    pool_size  = max(n_customers // 4, 1_000)
    session_pool = [f"SES{i:07d}" for i in range(1, pool_size + 1)]

    print(f"\n[3/3] events     ->  {path}")
    written = 0
    with path.open("w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(["event_id", "user_id", "event_type", "event_timestamp",
                    "session_id", "duration_seconds"])
        batch: list = []
        for eid in range(1, n + 1):
            ts = start + timedelta(seconds=random.randint(0, span_secs))
            batch.append([
                eid,
                random.randint(1, n_customers),
                random.choice(EVENT_TYPES),
                ts.strftime("%Y-%m-%d %H:%M:%S"),
                random.choice(session_pool),
                random.randint(1, 600),
            ])
            if len(batch) >= _BATCH:
                w.writerows(batch)
                written += len(batch)
                batch = []
                _progress("events   ", written, n)

        if batch:
            w.writerows(batch)
            written += len(batch)
            _progress("events   ", written, n)

    print(f"\n  wrote {written:,} rows")


# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------

def main() -> None:
    parser = argparse.ArgumentParser(
        description="Generate Lab 3.2 sample CSV files with Faker",
        formatter_class=argparse.ArgumentDefaultsHelpFormatter,
    )
    parser.add_argument("--customers", type=int, default=3_000,     metavar="N",
                        help="Number of customer rows")
    parser.add_argument("--orders",    type=int, default=50_000,    metavar="N",
                        help="Number of order rows")
    parser.add_argument("--events",    type=int, default=1_000_000, metavar="N",
                        help="Number of event rows")
    parser.add_argument("--seed",      type=int, default=42,        metavar="N",
                        help="Random seed for reproducibility")
    parser.add_argument("--outdir",    type=str, default="data",
                        help="Root output directory")
    args = parser.parse_args()

    random.seed(args.seed)
    fake = Faker()
    Faker.seed(args.seed)

    root = Path(args.outdir)
    print(f"\nLab 3.2 data generator  (seed={args.seed})")
    print(f"Target: {root.resolve()}/\n")

    generate_customers(fake, args.customers, root / "customers" / "customers.csv")
    generate_orders(args.orders, args.customers, root / "orders" / "orders.csv")
    generate_events(args.events, args.customers, root / "events" / "events.csv")

    print(f"\n{'-' * 56}")
    print(f"  customers : {args.customers:>10,}  rows")
    print(f"  orders    : {args.orders:>10,}  rows")
    print(f"  events    : {args.events:>10,}  rows")
    print(f"{'-' * 56}")
    print("\nUpload to S3 (replace <ACCOUNT_ID>):")
    print(f"  aws s3 sync {root}/ s3://data-lake-prod-<ACCOUNT_ID>/raw/")


if __name__ == "__main__":
    main()
