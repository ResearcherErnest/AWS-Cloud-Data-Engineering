# Lab 4.3 - Change Data Capture with DMS and Incremental Loading

## Objectives

- Simulate CDC captures for INSERT, UPDATE, and DELETE changes
- Upload source and CDC files to S3 using the lab folder structure
- Run a Glue job that applies CDC changes to a merged Parquet table
- Understand how DMS full-load-and-CDC maps to this workflow in production

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|----------------|
| **Reliability** | CDC merge logic handles inserts, updates, deletes, duplicates, and null keys |
| **Operational Excellence** | Repeatable Terraform deployment and CloudWatch logging for the Glue job |
| **Cost Optimization** | Core lab avoids always-on RDS and DMS; real DMS stack is opt-in |

## Architecture

```mermaid
flowchart LR
    Local["Sample CSV files\nsource + CDC captures"]
    S3["S3 data lake\ncdc/orders/source\ncdc/orders/changes"]
    Glue["Glue Job\nOrderCDCMerge"]
    Out["S3 Parquet\ncdc/orders/merged"]

    Local --> S3
    S3 --> Glue
    Glue --> Out
```

## Key Configuration

| Setting | Value | Why |
|---------|-------|-----|
| `source_orders.csv` | 10 rows | Initial order table |
| `cdc_insert_batch1.csv` | 3 inserts | Adds orders 11, 12, 13 |
| `cdc_update_batch1.csv` | 3 updates | Marks orders 3, 4, 6 as completed |
| `cdc_delete_batch1.csv` | 2 deletes | Removes orders 2 and 8 |
| Glue output | Parquet | Matches the lab's final data lake target |

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
# edit aws_account_id; the bucket data-lake-prod-ACCOUNT_ID should already exist from the S3 data lake lab

terraform init
terraform apply

aws glue start-job-run --job-name $(terraform output -raw glue_job_name)
```

Expected merge math: `10 + 3 inserts - 2 deletes = 11` final orders. Updates change
orders 3, 4, and 6 without changing the row count.

## Advanced Real DMS Stack

The PDF treats real RDS + DMS setup as the advanced production path. This Terraform
keeps that path available but disabled by default to avoid unnecessary cost and a
half-configured source database during the core simulated lab.

Set this in `terraform.tfvars` only when you want the advanced stack:

```hcl
enable_real_dms     = true
rds_master_password = "ChangeMe123!"
```

When enabled, Terraform creates private RDS MySQL, a `dms.t3.micro` replication
instance, MySQL and S3 DMS endpoints, and a full-load-and-CDC task. The S3 target is
configured for Parquet output.

## Teardown

```bash
terraform destroy -auto-approve
```

Core lab cost is mainly Glue runtime and small S3 storage. Advanced real DMS adds
RDS + DMS hourly cost until destroyed.
