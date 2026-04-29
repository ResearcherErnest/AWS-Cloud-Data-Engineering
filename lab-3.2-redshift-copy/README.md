# Lab 3.2 — COPY Command Optimization and Redshift Spectrum

## Objectives

- Use the COPY command to bulk-load S3 data into Redshift efficiently
- Inspect STL_LOAD_ERRORS and STL_LOAD_COMMITS for diagnostics
- Create an external schema backed by the Glue Data Catalog
- Query cold S3 data via Redshift Spectrum without loading it

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Performance Efficiency** | COPY parallel load from S3; Spectrum avoids redundant data movement |
| **Cost Optimization** | Query cold data in S3 via Spectrum instead of loading into Redshift |

## Architecture

```mermaid
flowchart LR
    S3["S3\nraw/test_customers.csv"]
    COPY["COPY command\n(IAM role)"]
    RS["Redshift\ncustomers table"]
    SPEC["Spectrum\nexternal schema"]
    GLUE["Glue Catalog\naws_progressive_labs_raw"]
    S3_COLD["S3 raw/\n(cold data at rest)"]

    S3 -->|bulk load| COPY --> RS
    RS -->|external schema| SPEC --> GLUE --> S3_COLD
```

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply

# Connect and run SQL
psql -h $(terraform output -raw redshift_endpoint | cut -d: -f1) \
     -p 5439 -U admin -d datawarehouse \
     -f sql/copy_commands.sql
```

## Key SQL Files

| File | Purpose |
|------|---------|
| `sql/copy_commands.sql` | COPY load, Spectrum external schema, diagnostic queries |

## Teardown

```bash
terraform destroy -auto-approve
# Cost: $0.25/hr — destroy immediately after completing the lab
```
