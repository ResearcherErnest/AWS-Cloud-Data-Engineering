# Lab 4.3 — Change Data Capture with DMS and Incremental Loading

## Objectives

- Configure RDS MySQL with binary logging enabled for CDC
- Create a DMS replication instance and run full-load + CDC task
- Stream incremental changes from MySQL to S3 in near-real-time
- Understand the DMS table mapping rules and task settings

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Reliability** | Full-load + CDC ensures no data loss; DMS handles connection retries |
| **Operational Excellence** | Date-partitioned S3 output; DMS logging enabled |
| **Cost Optimization** | db.t3.micro + dms.t3.micro; skip_final_snapshot on RDS |

## Architecture

```mermaid
flowchart LR
    subgraph VPC["VPC — Private Subnets"]
        RDS["RDS MySQL 8.0\ndb.t3.micro\nbinlog_format=ROW"]
        DMS["DMS t3.micro\nfull-load-and-cdc"]
    end
    S3["S3 data-lake\ncdc-output/\nGZIP partitioned\nby YYYYMMDD"]

    RDS -->|binary log stream| DMS
    DMS -->|full load + CDC writes| S3
```

## Key Configuration

| Setting | Value | Why |
|---------|-------|-----|
| `binlog_format` | ROW | Required for DMS to capture row-level changes |
| `migration_type` | `full-load-and-cdc` | Initial snapshot + ongoing changes |
| `date_partition_enabled` | true | Partitions S3 output by date for Athena efficiency |
| `include_op_for_full_load` | true | Tags each row with I/U/D operation type |

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply

# Start the replication task
aws dms start-replication-task \
  --replication-task-arn $(terraform output -raw dms_task_arn) \
  --start-replication-task-type start-replication

# Monitor task status
aws dms describe-replication-tasks \
  --filters Name=replication-task-arn,Values=$(terraform output -raw dms_task_arn) \
  --query "ReplicationTasks[0].[Status,ReplicationTaskStats]"
```

## Teardown

```bash
# Stop task first
aws dms stop-replication-task \
  --replication-task-arn $(terraform output -raw dms_task_arn)

terraform destroy -auto-approve
# Cost: RDS $0.018/hr + DMS $0.018/hr = ~$0.04/hr total
```
