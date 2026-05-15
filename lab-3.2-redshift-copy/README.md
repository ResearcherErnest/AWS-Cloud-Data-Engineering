# Lab 3.2 — COPY Command Optimization and Redshift Spectrum

## Objectives

- Use the COPY command to bulk-load S3 data into Redshift efficiently across three tables
- Inspect STL_LOAD_ERRORS and STL_LOAD_COMMITS for diagnostics and throughput analysis
- Create an external schema backed by the Glue Data Catalog
- Define a Spectrum external table that queries S3 data without loading it
- Compare COPY (hot data) vs Spectrum (cold data) — speed, cost, and when to use each

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Performance Efficiency** | COPY parallel load from S3 per-directory prefix; DISTKEY on `orders.customer_id` for join locality |
| **Cost Optimization** | Spectrum queries cold `events` data directly from S3 — no cluster storage consumed |

## Architecture

```mermaid
flowchart LR
    S3C["S3 raw/customers/"]
    S3O["S3 raw/orders/"]
    S3E["S3 raw/events/"]

    COPY["COPY command\n(IAM role)"]
    RS_C["Redshift\ncustomers"]
    RS_O["Redshift\norders"]
    RS_EV["Redshift\nevents"]

    SPEC["Spectrum\nspectrum_events"]
    GLUE["Glue Catalog\n<project>_spectrum"]
    S3E2["S3 raw/events/\n(cold data at rest)"]

    S3C -->|bulk load| COPY --> RS_C
    S3O -->|bulk load| COPY --> RS_O
    S3E -->|bulk load| COPY --> RS_EV
    RS_EV -->|external schema| SPEC --> GLUE --> S3E2
```

## Quick Start

```bash
# 1. Configure variables
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars — set aws_account_id and redshift_master_password

# 2. Provision infrastructure
terraform init && terraform apply

# 3. Upload sample data to S3 (three separate prefixes for Spectrum compatibility)
BUCKET="data-lake-prod-$(terraform output -raw redshift_iam_role_arn | grep -oP '\d{12}')"
aws s3 cp data/customers.csv s3://$BUCKET/raw/customers/customers.csv
aws s3 cp data/orders.csv     s3://$BUCKET/raw/orders/orders.csv
aws s3 cp data/events.csv     s3://$BUCKET/raw/events/events.csv

# 4. Get placeholder values for the SQL file
terraform output

# 5. Connect and run SQL
psql -h $(terraform output -raw redshift_endpoint | cut -d: -f1) \
     -p 5439 -U admin -d datawarehouse \
     -f sql/copy_commands.sql
```

> Replace `<ACCOUNT_ID>`, `<REGION>`, and `<GLUE_DB>` in `sql/copy_commands.sql`
> before executing. `<GLUE_DB>` = `terraform output spectrum_glue_database`.

## File Reference

| File | Purpose |
|------|---------|
| `sql/copy_commands.sql` | All DDL, COPY commands, diagnostics, Spectrum setup, and comparison queries |
| `data/customers.csv` | 10-row sample — customer_id, customer_name, country, signup_date, lifetime_value |
| `data/orders.csv` | 15-row sample — order_id, customer_id, product, amount, order_date |
| `data/events.csv` | 20-row sample — event_id, user_id, event_type, event_timestamp, session_id, duration_seconds |

## Tables Created

| Table | Type | Dist style | Sort key |
|-------|------|-----------|----------|
| `customers` | COPY (Redshift) | EVEN | signup_date |
| `orders` | COPY (Redshift) | KEY (customer_id) | order_date |
| `events` | COPY (Redshift) | EVEN | event_timestamp |
| `spectrum_events.events_external` | Spectrum (S3) | — | — |

## Success Criteria

- [ ] All three CSV files uploaded to S3 under separate prefixes
- [ ] `customers`, `orders`, `events` tables created and COPY successful
- [ ] `SELECT COUNT(*)` confirms correct row counts for all three tables
- [ ] `stl_load_errors` query returns zero errors
- [ ] Spectrum external schema `spectrum_events` created
- [ ] `spectrum_events.events_external` external table created
- [ ] Spectrum `COUNT(*)` matches the loaded `events` count
- [ ] COPY vs Spectrum aggregation comparison executed and timings noted

## Teardown

```bash
terraform destroy -auto-approve
# Cost: ~$0.25/hr for dc2.large — destroy immediately after completing the lab
```
