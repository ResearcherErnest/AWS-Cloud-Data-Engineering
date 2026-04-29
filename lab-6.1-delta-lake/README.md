# Lab 6.1 — Delta Lake ACID Transactions on EMR

## Objectives

- Configure EMR with Delta Lake 2.4 via Spark packages
- Demonstrate all ACID operations: INSERT, UPDATE, DELETE, MERGE (upsert)
- Use time travel to query historical versions of a Delta table
- Inspect the Delta transaction log in S3

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Reliability** | ACID transactions prevent partial writes; transaction log ensures consistency |
| **Performance Efficiency** | Columnar Parquet files + Delta log enables efficient time-travel queries |
| **Cost Optimization** | Auto-termination after 60 min idle; spot pricing optional |

## Architecture

```mermaid
flowchart LR
    subgraph EMR["EMR 6.15 Cluster (m5.xlarge)"]
        SPARK["Spark + Delta Lake 2.4\nACID engine"]
    end
    S3_SCRIPT["S3 emr-scripts/\ndelta_lake_demo.py"]
    S3_DELTA["S3 delta-tables/\ncustomers/\n_delta_log/ (transaction log)\nParquet data files"]

    S3_SCRIPT -->|submit step| SPARK
    SPARK -->|INSERT / UPDATE / DELETE / MERGE| S3_DELTA
    SPARK -->|time travel| S3_DELTA
```

## ACID Operations Demonstrated

| Operation | Code | Effect |
|-----------|------|--------|
| INSERT | `df.write.format("delta").save()` | Create initial table |
| UPDATE | `DeltaTable.update()` | Upgrade customer plan |
| DELETE | `DeltaTable.delete()` | Remove cancelled account |
| MERGE | `.merge().whenMatchedUpdateAll().whenNotMatchedInsertAll()` | Upsert batch |
| TIME TRAVEL | `.option("versionAsOf", 0)` | Read version 0 |

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply
# EMR cluster auto-runs the Delta Lake demo step on startup

# Monitor step
aws emr list-steps --cluster-id $(terraform output -raw emr_cluster_id) \
  --query "Steps[0].[Name,Status.State]"

# Inspect Delta transaction log
aws s3 ls $(terraform output -raw delta_table_path)customers/_delta_log/
```

## Teardown

```bash
terraform destroy -auto-approve
# EMR also auto-terminates after 60 minutes idle
```
