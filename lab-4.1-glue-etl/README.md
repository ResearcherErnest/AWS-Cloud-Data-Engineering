# Lab 4.1 — Glue ETL with PySpark

## Objectives

- Author a PySpark Glue job that reads CSV from raw/, applies transformations, and writes Parquet to processed/
- Use Glue job bookmarks to process only new files on re-runs
- Stream continuous logs to CloudWatch for debugging

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Performance Efficiency** | Parquet columnar output; partitioned by `plan`; G.1X workers |
| **Operational Excellence** | Job bookmarks prevent re-processing; CloudWatch continuous logging |

## Architecture

```mermaid
flowchart LR
    S3R["S3 raw/\nCSV files"]
    GLUE["Glue Job\npyspark-etl\nG.1X x2 workers"]
    S3P["S3 processed/\nParquet\npartitioned by plan"]
    CW["CloudWatch\nLogs"]

    S3R -->|Extract| GLUE
    GLUE -->|Load| S3P
    GLUE -->|Continuous logs| CW
```

## Transformations Applied

| Column | Transformation |
|--------|---------------|
| `customer_id` | Cast to Integer |
| `signup_date` | Parse to Date |
| `email` | Lowercase + trim |
| `first_name`, `last_name` | Trim whitespace |
| `plan` | Lowercase + trim |
| `full_name` | Derived: `first_name || ' ' || last_name` |
| `signup_year`, `signup_month` | Derived from `signup_date` |

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply

# Start the job manually
aws glue start-job-run --job-name $(terraform output -raw glue_job_name)

# Monitor job status
aws glue get-job-runs --job-name $(terraform output -raw glue_job_name) \
  --query "JobRuns[0].[JobRunState,StartedOn,CompletedOn]"
```

## Teardown

```bash
terraform destroy -auto-approve
# Billed per DPU-minute only when job is running (~$0.44/DPU-hr)
```
