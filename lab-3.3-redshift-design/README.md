# Lab 3.3 Table Design: DISTKEY, SORTKEY, and Compression

## Objectives

- Inspect existing table structure with `svv_table_info` and `pg_table_def`
- Apply DISTKEY to co-locate joins and eliminate cross-node data movement
- Apply SORTKEY / COMPOUND SORTKEY for zone-map block pruning on range queries
- Choose optimal compression encodings (RAW, DELTA, ZSTD, LZO, BYTEDICT) per column type
- Measure query improvement and storage reduction before and after optimization
- Implement advanced patterns: SCD Type 2, fact tables, time-series

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Performance Efficiency** | DISTKEY co-locates `customers`/`orders` joins; COMPOUND SORTKEY on events prunes by time and type |
| **Cost Optimization** | BYTEDICT on low-cardinality strings + DELTA on dates/timestamps achieves 70–80% storage reduction |

## Architecture

```mermaid
flowchart LR
    S3["S3\nraw/customers, orders, events"]
    COPY["COPY command"]

    subgraph Cluster["Redshift — datawarehouse"]
        direction TB
        C["customers\nDISTKEY(customer_id)\nSORTKEY(signup_date)\nZSTD/DELTA/BYTEDICT"]
        O["orders\nDISTKEY(customer_id)\nSORTKEY(order_date)\nDELTA/ZSTD"]
        E["events\nDISTKEY(user_id)\nCOMPOUND SORTKEY\n(event_timestamp, event_type)\nDELTA/BYTEDICT/LZO"]
    end

    S3 --> COPY --> C & O & E
    C -->|co-located join| O
```

## Table Design Decisions

| Table | DISTKEY | SORTKEY | Key encodings |
|-------|---------|---------|---------------|
| `customers` | `customer_id` | `signup_date` | RAW (int), ZSTD (name), BYTEDICT (country), DELTA (date) |
| `orders` | `customer_id` | `order_date` | RAW (distkey), DELTA (id, date), ZSTD (amount, product) |
| `events` | `user_id` | COMPOUND (`event_timestamp`, `event_type`) | RAW (distkey), DELTA (timestamp, duration), BYTEDICT (event_type), LZO (session_id) |

## Distribution Style Reference

| Style | When to use |
|-------|-------------|
| `KEY` | Frequent joins / filters on a high-cardinality column — use the same key on both sides |
| `EVEN` | No clear join key; uniform spread, but joins require data movement |
| `ALL` | Small dimension tables (< a few million rows) — full copy on every node slice |
| `AUTO` | Let Redshift decide based on table size — recommended for new schemas |

## SQL Sections

| Section | What it does |
|---------|-------------|
| 1 — Inspect | `svv_table_info` + `pg_table_def` to audit current design |
| 2 — Dist comparison | Side-by-side EVEN / KEY / ALL / AUTO tables for `orders` |
| 3 — Optimized tables | DROP + CREATE `customers`, `orders`, `events` with DISTKEY + SORTKEY |
| 4 — COPY (no compression) | Load 3k / 50k / 1M rows from S3 |
| 5 — ANALYZE COMPRESSION | Get per-column encoding recommendations from Redshift |
| 6 — Compressed tables | Recreate tables with DELTA / ZSTD / BYTEDICT / LZO encodings |
| 7 — COPY (compressed) | Reload with `COMPUPDATE OFF` (encodings already applied) |
| 8 — Performance tests | Customer lookup, co-located join, date range, event aggregation, EXPLAIN |
| 9 — Skew analysis | `svv_diskusage` slice distribution — detect hot slices |
| 10 — Advanced patterns | SCD Type 2, fact table, IoT time-series |
| 11 — Troubleshooting | Find tables with no distkey, no sortkey, unencoded columns |

## Quick Start

```bash
# 1. Configure variables
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars — set aws_account_id, redshift_master_password

# 2. Provision cluster
terraform init && terraform apply

# 3. Substitute placeholders in SQL (data already in S3 from Lab 3.2)
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGION=$(aws configure get region)
sed -i -e "s/<ACCOUNT_ID>/${ACCOUNT_ID}/g" -e "s/<REGION>/${REGION}/g" sql/table_design.sql

# 4. Connect — cluster is private, use Query Editor v2 or Redshift Data API
psql -h $(terraform output -raw redshift_endpoint | cut -d: -f1) \
     -p 5439 -U admin -d datawarehouse \
     -f sql/table_design.sql
```

> Data prerequisite: Lab 3.2's `generate_data.py` must have been run and files uploaded to S3.
> If not, run from the `lab-3.2-redshift-copy/` directory:
> `python generate_data.py && aws s3 sync data/ s3://data-lake-prod-<ACCOUNT_ID>/raw/`

## Success Criteria

- [ ] `svv_table_info` shows `diststyle = KEY` and `sortkey1` populated for all 3 tables
- [ ] `pg_table_def` shows non-`none` encoding on all columns
- [ ] Row counts: customers = 3,000 | orders = 50,000 | events = 1,000,000
- [ ] Customer lookup (`WHERE customer_id = 5`) completes in < 1 second
- [ ] Co-located join (customers JOIN orders) completes in < 1 second
- [ ] Date range query (`WHERE order_date >= ...`) completes in < 1 second
- [ ] Event aggregation query completes in < 1 second
- [ ] `svv_diskusage` shows even slice distribution (no hot slices)
- [ ] `ANALYZE COMPRESSION` recommendations match applied encodings

## Teardown

```bash
terraform destroy -auto-approve
# ra3.xlplus x2 = ~$2.08/hr — destroy immediately after lab
```
