# Lab 5.2 — Apache Airflow on MWAA

> **CAUTION**: MWAA mw1.small costs **$0.49/hr (~$353/month)**. Deploy only when
> actively working on this lab. Run `terraform destroy` immediately after completing.

## Objectives

- Provision a managed Apache Airflow 2.9 environment on MWAA
- Deploy a DAG that orchestrates Glue Crawler → Glue ETL → output verification
- Understand MWAA networking requirements (NAT Gateway mandatory)
- Manage DAGs from S3 with automatic version-controlled sync

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Operational Excellence** | Managed Airflow removes scheduler/worker maintenance; DAGs in S3 |
| **Reliability** | Retries on Glue operators; task-level failure isolation |

## Architecture

```mermaid
flowchart TB
    subgraph VPC["VPC (NAT GW required)"]
        subgraph Private["Private Subnets (us-east-1a / 1b)"]
            MWAA["MWAA mw1.small\nAirflow 2.9.2"]
        end
        NAT["NAT Gateway\n(PyPI access)"]
    end
    S3B["S3 MWAA bucket\ndags/ | plugins/"]
    GLUE_C["Glue Crawler\nraw zone"]
    GLUE_J["Glue Job\nPySpark ETL"]
    S3P["S3 processed/\noutput verification"]

    S3B -->|sync DAGs| MWAA
    MWAA -->|triggers| GLUE_C --> GLUE_J --> S3P
    MWAA -->|outbound| NAT
```

## DAG: daily_data_pipeline

```
crawl_raw_data  >>  run_pyspark_etl  >>  verify_processed_output
```

| Task | Operator | Retries |
|------|---------|---------|
| `crawl_raw_data` | GlueCrawlerOperator | 2 |
| `run_pyspark_etl` | GlueJobOperator | 2 |
| `verify_processed_output` | PythonOperator | 2 |

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply
# MWAA environment takes 20-30 minutes to become AVAILABLE

# Access Airflow UI
echo "https://$(terraform output -raw mwaa_webserver_url)"

# Trigger DAG manually
aws mwaa create-cli-token --name $(terraform output -raw mwaa_environment_arn | cut -d/ -f2)
```

## Teardown

```bash
terraform destroy -auto-approve
# Verify destruction — MWAA deletion can take 10-15 minutes
aws mwaa get-environment --name aws-progressive-labs-airflow 2>&1
```
