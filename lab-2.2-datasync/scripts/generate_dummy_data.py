"""
generate_dummy_data.py
======================
Generates dummy CSV data files for Lab 2.2 - DataSync Batch Ingestion.
Uses the Faker library for realistic, non-hardcoded test data.

Output files (written to ../data/ by default):
  - customer_master.csv      (initial batch  -> upload to S3 raw/ BEFORE first sync)
  - sales_history.csv        (sales linked to initial customers)
  - transaction_log.csv      (payments linked to sales)
  - new_customers.csv        (incremental batch -> upload AFTER first sync)
  - new_sales.csv
  - new_transactions.csv

Usage:
  python generate_dummy_data.py                    # 20 customers, 5 incremental
  python generate_dummy_data.py --customers 100
  python generate_dummy_data.py --customers 500 --incremental 20 --output ./my_data
  python generate_dummy_data.py --seed 99          # reproducible output

Requirements:
  pip install faker
"""

import sys
import io
import csv
import random
import argparse
from datetime import datetime, timedelta
from pathlib import Path

from faker import Faker

# Force UTF-8 output so Windows cp1252 console doesn't choke
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8", errors="replace")

PRODUCT_CATEGORIES = [
    "Electronics", "Software", "Hardware", "Services", "Enterprise",
    "Cloud", "Security", "Networking", "Storage", "Analytics",
]

PAYMENT_METHODS = [
    "credit_card", "bank_transfer", "paypal", "wire_transfer",
    "debit_card", "mobile_money", "cheque",
]

# Weighted so most payments are 'completed'
PAYMENT_STATUSES = ["completed"] * 7 + ["pending"] * 2 + ["failed"] * 1


# ---------------------------------------------------------------------------
# Generators
# ---------------------------------------------------------------------------

def generate_customers(fake: Faker, start_id: int, count: int,
                       start_date: datetime, end_date: datetime) -> list:
    """Generate a list of customer dicts using Faker."""
    customers = []
    seen_emails = set()
    for i in range(count):
        email = fake.unique.email()
        # Fallback deduplication in case unique pool is exhausted
        while email in seen_emails:
            email = fake.email()
        seen_emails.add(email)

        signup = fake.date_time_between(start_date=start_date, end_date=end_date)
        customers.append({
            "customer_id": start_id + i,
            "name":        fake.name(),
            "email":       email,
            "phone":       fake.phone_number(),
            "address":     fake.address().replace("\n", ", "),
            "signup_date": signup.strftime("%Y-%m-%d"),
        })
    return customers


def generate_sales(fake: Faker, start_id: int, customers: list,
                   start_date: datetime, end_date: datetime) -> list:
    """Each customer gets 0-3 sales."""
    sales = []
    sid = start_id
    for customer in customers:
        for _ in range(random.randint(0, 3)):
            sale_date = fake.date_time_between(start_date=start_date, end_date=end_date)
            sales.append({
                "sale_id":          sid,
                "customer_id":      customer["customer_id"],
                "amount":           round(random.uniform(50, 9999), 2),
                "sale_date":        sale_date.strftime("%Y-%m-%d"),
                "product_category": random.choice(PRODUCT_CATEGORIES),
            })
            sid += 1
    return sales


def generate_transactions(fake: Faker, start_id: int, sales: list,
                          start_date: datetime, end_date: datetime) -> list:
    """One transaction per sale."""
    transactions = []
    tid = start_id
    for sale in sales:
        txn_time = fake.date_time_between(start_date=start_date, end_date=end_date)
        transactions.append({
            "transaction_id": tid,
            "sale_id":        sale["sale_id"],
            "payment_method": random.choice(PAYMENT_METHODS),
            "status":         random.choice(PAYMENT_STATUSES),
            "timestamp":      txn_time.strftime("%Y-%m-%d %H:%M:%S"),
        })
        tid += 1
    return transactions


# ---------------------------------------------------------------------------
# Writer
# ---------------------------------------------------------------------------

def write_csv(filepath: Path, fieldnames: list, rows: list) -> None:
    filepath.parent.mkdir(parents=True, exist_ok=True)
    with open(filepath, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)
    print(f"  [OK] {len(rows):>5} rows  ->  {filepath.name}")


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def main():
    parser = argparse.ArgumentParser(
        description="Generate dummy CSV data for Lab 2.2 DataSync (uses Faker)."
    )
    parser.add_argument("--customers",   type=int, default=20,
                        help="Initial customer count (default: 20)")
    parser.add_argument("--incremental", type=int, default=5,
                        help="Incremental customer count for 2nd sync test (default: 5)")
    parser.add_argument("--output",      type=str, default=None,
                        help="Output directory (default: ../data/ next to this script)")
    parser.add_argument("--seed",        type=int, default=42,
                        help="Random seed for reproducibility (default: 42)")
    parser.add_argument("--locale",      type=str, default="en_US",
                        help="Faker locale, e.g. en_GB, de_DE (default: en_US)")
    args = parser.parse_args()

    # Init Faker + stdlib seed
    fake = Faker(args.locale)
    Faker.seed(args.seed)
    random.seed(args.seed)

    # Resolve output directory
    out_dir = Path(args.output) if args.output else Path(__file__).resolve().parent.parent / "data"

    print(f"\nOutput directory : {out_dir}")
    print(f"Initial customers: {args.customers}")
    print(f"Incremental batch: {args.incremental}")
    print(f"Locale / seed    : {args.locale} / {args.seed}\n")

    # Date windows
    initial_start = datetime(2024, 1, 1)
    initial_end   = datetime(2024, 6, 30)
    incr_start    = datetime(2024, 7, 1)
    incr_end      = datetime(2024, 12, 31)

    # == Initial batch ======================================================
    print(">> Generating INITIAL batch (upload to S3 raw/ BEFORE first DataSync run)...")

    customers_i = generate_customers(fake, 101, args.customers, initial_start, initial_end)
    sales_i     = generate_sales(fake, 1001, customers_i, initial_start, initial_end)
    txns_i      = generate_transactions(fake, 5001, sales_i, initial_start, initial_end)

    write_csv(out_dir / "customer_master.csv",
              ["customer_id", "name", "email", "phone", "address", "signup_date"],
              customers_i)
    write_csv(out_dir / "sales_history.csv",
              ["sale_id", "customer_id", "amount", "sale_date", "product_category"],
              sales_i)
    write_csv(out_dir / "transaction_log.csv",
              ["transaction_id", "sale_id", "payment_method", "status", "timestamp"],
              txns_i)

    # == Incremental batch ==================================================
    print("\n>> Generating INCREMENTAL batch (upload to S3 raw/ AFTER first sync)...")

    customers_n = generate_customers(fake, 101 + args.customers, args.incremental,
                                     incr_start, incr_end)
    sales_n     = generate_sales(fake, 1001 + len(sales_i), customers_n,
                                 incr_start, incr_end)
    txns_n      = generate_transactions(fake, 5001 + len(txns_i), sales_n,
                                        incr_start, incr_end)

    write_csv(out_dir / "new_customers.csv",
              ["customer_id", "name", "email", "phone", "address", "signup_date"],
              customers_n)
    write_csv(out_dir / "new_sales.csv",
              ["sale_id", "customer_id", "amount", "sale_date", "product_category"],
              sales_n)
    write_csv(out_dir / "new_transactions.csv",
              ["transaction_id", "sale_id", "payment_method", "status", "timestamp"],
              txns_n)

    # == Summary ============================================================
    sep = "=" * 54
    print(f"""
{sep}
Done!  All files written to: {out_dir}

INITIAL BATCH
  customer_master.csv  -> {len(customers_i):>4} customers
  sales_history.csv    -> {len(sales_i):>4} sales
  transaction_log.csv  -> {len(txns_i):>4} transactions

INCREMENTAL BATCH
  new_customers.csv    -> {len(customers_n):>4} customers
  new_sales.csv        -> {len(sales_n):>4} sales
  new_transactions.csv -> {len(txns_n):>4} transactions

Lab workflow:
  1. terraform apply
  2. aws s3 cp ../data/ s3://data-lake-prod-<ACCOUNT_ID>/raw/ --recursive \\
       --exclude "new_*"
  3. Run DataSync task  (or wait for 03:00 UTC schedule)
  4. Verify s3://.../processed/ has customer_master, sales_history, transaction_log
  5. aws s3 cp ../data/new_customers.csv s3://.../raw/
  6. Re-run DataSync task -> only new_customers.csv should be copied
{sep}
""")


if __name__ == "__main__":
    main()
