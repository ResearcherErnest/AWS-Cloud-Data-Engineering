># AWS Progressive Labs -- Terraform IaC Implementation Plan

## Overview

Implement 16 AWS labs and 2 hands-on challenges as Infrastructure as Code using Terraform. Each lab is self-contained on its own Git branch, follows the AWS Well-Architected Framework (WAF), and includes automated teardown to minimize costs (target: under $0.01/hour when idle).

**Repository**: `C:\Users\Amalitech\OneDrive - AmaliTech gGmbH\Desktop\AWS`
**Region**: `us-east-1`

---

## User Review Required

> [!IMPORTANT]
> **AWS Credentials**: You must have AWS CLI configured with credentials that have sufficient permissions (AdministratorAccess or equivalent) before running any lab. Confirm your preferred authentication method (AWS CLI profiles, environment variables, or SSO).

> [!WARNING]
> **Cost Control**: Labs 1.2 (NAT Gateway: $0.045/hr), 2.3 (Kinesis shards: $0.015/shard/hr), 3.1-3.3 (Redshift dc2.large: $0.25/hr), 5.2 (MWAA: $0.49/hr), and 6.1 (EMR: varies) carry significant per-hour charges. Each lab includes `terraform destroy` as the primary teardown mechanism. Always destroy after completing a lab session.

> [!IMPORTANT]
> **Hands-On Challenges**: The two challenge projects (Streaming Telemetry, Telecom Analytics Warehouse) are capstone assessments. Confirm whether these should also be Terraform-managed or if they are intended for manual AWS Console work as evaluation exercises.

## Open Questions

1. **State Backend**: Should Terraform state be stored locally (default) or in a remote S3 backend? Remote is recommended for team collaboration but adds setup complexity.
2. **AWS Account ID**: Needed for IAM ARNs and S3 bucket naming (global uniqueness). Will be parameterized via `terraform.tfvars`.
3. **Challenge Labs**: Include the 2 Hands-On Challenges (Streaming Telemetry, Telecom Analytics Warehouse) as separate Terraform labs, or leave them as manual exercises?

## Lab Inventory and Branch Mapping

| # | Lab ID | Title | Branch | Key AWS Services | Est. Cost/hr |
|---|--------|-------|--------|-----------------|-------------|
| 1 | 1.1 | IAM Setup for Data Engineering | `lab/1.1-iam` | IAM | $0.00 |
| 2 | 1.2 | VPC, Subnets, Network Setup | `lab/1.2-vpc` | VPC, NAT GW, Endpoints | $0.045 |
| 3 | 1.3 | S3 Data Lake Foundation | `lab/1.3-s3-datalake` | S3, CloudTrail | $0.00 |
| 4 | 2.1 | Glue Data Crawler and Catalog | `lab/2.1-glue-crawler` | Glue, Athena | $0.00 |
| 5 | 2.2 | DataSync Batch Ingestion | `lab/2.2-datasync` | DataSync, EC2, S3 | $0.02 |
| 6 | 2.3 | Kinesis Real-Time Streaming | `lab/2.3-kinesis` | Kinesis, Firehose, S3 | $0.06 |
| 7 | 3.1 | Redshift Cluster Setup + Security | `lab/3.1-redshift` | Redshift, VPC | $0.25 |
| 8 | 3.2 | COPY Command Optimization | `lab/3.2-redshift-copy` | Redshift, S3, Spectrum | $0.25 |
| 9 | 3.3 | Table Design (DistKey, SortKey) | `lab/3.3-redshift-design` | Redshift | $0.25 |
| 10 | 4.1 | Glue ETL with PySpark | `lab/4.1-glue-etl` | Glue, S3 | $0.44 |
| 11 | 4.2 | Schema Evolution and Versioning | `lab/4.2-schema-evolution` | Glue, S3 | $0.44 |
| 12 | 4.3 | CDC with DMS + Incremental Loading | `lab/4.3-cdc-dms` | DMS, RDS, S3 | $0.05 |
| 13 | 5.1 | Step Functions Orchestration | `lab/5.1-step-functions` | Step Functions, Lambda | $0.00 |
| 14 | 5.2 | Apache Airflow on MWAA | `lab/5.2-mwaa-airflow` | MWAA, S3 | $0.49 |
| 15 | 6.1 | Delta Lake - ACID Transactions | `lab/6.1-delta-lake` | EMR, S3 | $0.10 |
| 16 | 6.2 | Lambda + DynamoDB Real-Time Analytics | `lab/6.2-lambda-dynamodb` | Lambda, DynamoDB, API GW | $0.00 |
| C1 | C-1 | Streaming Telemetry Project | `challenge/streaming-telemetry` | Kinesis Firehose, Glue, S3 | $0.02 |
| C2 | C-2 | Telecom Analytics Warehouse | `challenge/telecom-warehouse` | Redshift, Spectrum, S3 | $0.25 |

## Repository Structure

```
AWS/
├── .gitignore
├── README.md                    # Master index, lab progression guide
├── modules/                     # Shared Terraform modules (reused across labs)
│   ├── vpc/                     # VPC module (subnets, gateways, endpoints)
│   ├── iam/                     # IAM roles and policies module
│   ├── s3-datalake/             # S3 bucket with governance module
│   └── security-groups/         # Security groups module
├── lab-1.1-iam/
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── terraform.tfvars.example
│   ├── README.md                # Lab-specific documentation
│   └── teardown.md              # Teardown instructions
├── lab-1.2-vpc/
│   ├── ...                      # Same pattern
├── lab-1.3-s3-datalake/
├── lab-2.1-glue-crawler/
├── lab-2.2-datasync/
├── lab-2.3-kinesis/
│   ├── ...
│   └── scripts/                 # Python producer/consumer scripts
│       ├── kinesis_producer.py
│       └── kinesis_consumer.py
├── lab-3.1-redshift/
├── lab-3.2-redshift-copy/
├── lab-3.3-redshift-design/
│   └── sql/                     # SQL scripts for table design
├── lab-4.1-glue-etl/
│   └── scripts/                 # PySpark ETL scripts
├── lab-4.2-schema-evolution/
├── lab-4.3-cdc-dms/
├── lab-5.1-step-functions/
│   └── state-machines/          # Step Function definitions
├── lab-5.2-mwaa-airflow/
│   └── dags/                    # Airflow DAG files
├── lab-6.1-delta-lake/
├── lab-6.2-lambda-dynamodb/
│   └── functions/               # Lambda function code
├── challenge-streaming-telemetry/
│   └── scripts/                 # Telemetry data generator
└── challenge-telecom-warehouse/
    └── sql/                     # CDR schema and queries
```

## Shared Foundation (All Labs)

### Common Terraform Configuration

Each lab directory will contain:

- **`providers.tf`** -- AWS provider locked to `us-east-1`, Terraform version constraint `>= 1.5`
- **`variables.tf`** -- Common variables: `aws_region`, `project_name`, `environment`, `aws_account_id`
- **`outputs.tf`** -- Resource IDs, ARNs, and connection strings
- **`terraform.tfvars.example`** -- Template with placeholder values
- **`README.md`** -- Lab objectives, WAF pillars addressed, architecture diagram (Mermaid), step-by-step instructions
- **`teardown.md`** -- Explicit teardown steps and cost verification

### WAF Pillar Mapping Per Lab

Each lab README will document which WAF pillars it addresses:

| Pillar | Labs |
|--------|------|
| **Operational Excellence** | All (IaC, tagging, documentation) |
| **Security** | 1.1 (IAM), 1.2 (SGs, private subnets), 1.3 (encryption, policies), 3.1 (Redshift security) |
| **Reliability** | 1.2 (multi-AZ), 1.3 (versioning, replication), 2.2 (checksums), 2.3 (Firehose durability) |
| **Performance Efficiency** | 2.3 (sharding), 3.2 (COPY optimization), 3.3 (DistKey/SortKey), 4.1 (PySpark) |
| **Cost Optimization** | 1.2 (VPC endpoints vs NAT), 1.3 (lifecycle policies, storage classes), All (teardown) |
| **Sustainability** | All (right-sizing, auto-delete temp data, lifecycle policies) |

### Tagging Strategy

All resources will carry these tags (enforced via `default_tags` in provider):

```hcl
default_tags {
  tags = {
    Project     = "aws-progressive-labs"
    Lab         = var.lab_id       # e.g., "1.1", "2.3"
    Environment = "lab"
    ManagedBy   = "terraform"
    Owner       = "DataEngineering"
    CostCenter  = "Training"
  }
}
```

## Proposed Changes

### Phase 1: Foundation (Labs 1.1 -- 1.3)

These labs build the base infrastructure that subsequent labs depend on.

#### Lab 1.1: IAM Setup for Data Engineering
**Branch**: `lab/1.1-iam`
**Cost**: $0.00 (IAM is free)

##### [NEW] lab-1.1-iam/main.tf

Terraform resources:
- `aws_iam_role.data_engineer` -- Trust policy for EC2, 7 managed policies attached
- `aws_iam_role.glue_service` -- Trust policy for Glue, 4 managed policies
- `aws_iam_role.lambda_execution` -- Trust policy for Lambda, 5 managed policies
- `aws_iam_role.redshift` -- Trust policy for Redshift, 2 managed policies
- `aws_iam_role.analyst_readonly` -- Trust policy for EC2, 4 read-only policies
- `aws_iam_policy.datalake_bucket_access` -- Custom JSON policy: S3 `data-lake-*` access + deny unencrypted uploads
- `aws_iam_role_policy_attachment` -- All policy-to-role attachments

##### [NEW] lab-1.1-iam/outputs.tf

Exports all role ARNs and policy ARN for use by downstream labs.

**Teardown**: `terraform destroy` -- removes all roles and policies. No cost implication.

#### Lab 1.2: VPC, Subnets, Network Setup
**Branch**: `lab/1.2-vpc`
**Cost**: NAT Gateway $0.045/hr + Elastic IP. VPC, subnets, IGW, endpoints, route tables, SGs are free.

##### [NEW] lab-1.2-vpc/main.tf

Terraform resources:
- `aws_vpc.data_platform` -- CIDR `10.0.0.0/16`, DNS support enabled
- `aws_subnet.public_1a` -- `10.0.1.0/24`, `us-east-1a`
- `aws_subnet.private_1a` -- `10.0.2.0/24`, `us-east-1a`
- `aws_subnet.private_1b` -- `10.0.3.0/24`, `us-east-1b`
- `aws_internet_gateway.main` -- Attached to VPC
- `aws_eip.nat` -- For NAT Gateway
- `aws_nat_gateway.main` -- In public subnet (conditionally created via `var.enable_nat_gateway`)
- `aws_route_table.public` -- Route to IGW
- `aws_route_table.private` -- Route to NAT GW (when enabled)
- `aws_route_table_association` -- 3 associations
- `aws_security_group.public_nat` -- HTTPS inbound from `0.0.0.0/0`
- `aws_security_group.private_compute` -- Self-referencing + from public SG
- `aws_security_group.private_db` -- MySQL 3306 + PostgreSQL 5432 from compute SG
- `aws_vpc_endpoint.s3` -- Gateway type, free
- `aws_vpc_endpoint.dynamodb` -- Gateway type, free
- `aws_vpc_endpoint.secretsmanager` -- Interface type

> [!TIP]
> NAT Gateway is behind a `var.enable_nat_gateway` toggle (default: `false`). This lets you deploy the VPC without the $0.045/hr NAT cost. Enable it only when labs require outbound internet from private subnets.

**Teardown**: `terraform destroy` -- removes all networking resources including NAT GW and EIP.

#### Lab 1.3: S3 Data Lake Foundation
**Branch**: `lab/1.3-s3-datalake`
**Cost**: $0.00 (test data is negligible, S3 is pay-per-use)

##### [NEW] lab-1.3-s3-datalake/main.tf

Terraform resources:
- `aws_s3_bucket.data_lake` -- `data-lake-prod-{account_id}`
- `aws_s3_bucket.data_lake_logs` -- `data-lake-prod-logs-{account_id}`
- `aws_s3_bucket_versioning.data_lake` -- Enabled
- `aws_s3_bucket_server_side_encryption_configuration.data_lake` -- SSE-S3 with bucket key
- `aws_s3_bucket_public_access_block.data_lake` -- All 4 blocks enabled
- `aws_s3_bucket_logging.data_lake` -- Target: logs bucket, prefix `s3-access-logs/`
- `aws_s3_bucket_lifecycle_configuration.data_lake` -- 3 rules (processed->Glacier 90d, temp->delete 1d, archive->Deep Archive 30d->delete 2555d)
- `aws_s3_bucket_policy.data_lake` -- Enforce SSL, deny unencrypted uploads, allow DataEngineer/Glue/Redshift roles
- `aws_s3_object.folders` -- Create `raw/`, `processed/`, `curated/`, `temp/`, `archive/` prefix objects
- `aws_s3_object.test_data` -- Upload `test_customers.csv` to `raw/`
- `aws_cloudtrail.data_lake_audit` -- Trail logging S3 data events

##### [NEW] lab-1.3-s3-datalake/data/test_customers.csv

Sample CSV with 5 customer records (as specified in lab).

**Teardown**: `terraform destroy` -- empties and deletes buckets, removes CloudTrail. S3 requires bucket emptying before deletion; will use a `null_resource` with `aws s3 rb --force` provisioner on destroy.


### Phase 2: Data Ingestion (Labs 2.1 -- 2.3)

#### Lab 2.1: Glue Data Crawler and Catalog
**Branch**: `lab/2.1-glue-crawler`
**Cost**: Glue Crawler charges per DPU-hour (~$0.44/hr when running, but crawls take minutes)

##### [NEW] lab-2.1-glue-crawler/main.tf

- `aws_glue_catalog_database.raw_data` -- Database for raw data catalog
- `aws_glue_crawler.raw_crawler` -- Crawls `s3://data-lake-prod-xxx/raw/`, uses GlueServiceRole
- `aws_glue_crawler.processed_crawler` -- Crawls `processed/`
- `aws_athena_workgroup.lab` -- Workgroup with output to S3 logs bucket
- Sample Athena queries in `sql/` directory

**Teardown**: `terraform destroy` -- removes crawlers, databases, workgroup.

---

#### Lab 2.2: DataSync Batch Ingestion
**Branch**: `lab/2.2-datasync`
**Cost**: EC2 t2.micro ($0.0116/hr), DataSync per-task execution (~$0.025/run)

##### [NEW] lab-2.2-datasync/main.tf

- `aws_instance.datasync_test_server` -- t2.micro in private subnet, Amazon Linux 2
- `aws_datasync_location_s3.source` -- raw/ folder
- `aws_datasync_location_s3.destination` -- processed/ folder
- `aws_datasync_task.raw_to_processed` -- Sync mode, daily schedule at 03:00 UTC
- `aws_sns_topic.datasync_notifications`
- `aws_cloudwatch_metric_alarm.datasync_failure`
- Sample CSV data files in `data/`

**Teardown**: `terraform destroy` -- terminates EC2, removes DataSync task and locations.

#### Lab 2.3: Kinesis Real-Time Streaming
**Branch**: `lab/2.3-kinesis`
**Cost**: 4 shards at $0.015/shard/hr = $0.06/hr + Firehose $0.029/GB

##### [NEW] lab-2.3-kinesis/main.tf

- `aws_kinesis_stream.user_events` -- 4 shards, provisioned mode
- `aws_kinesis_firehose_delivery_stream.to_s3` -- Source: Kinesis stream, Dest: S3 `streaming-data/`
- IAM roles for Firehose
- CloudWatch dashboard for stream metrics

##### [NEW] lab-2.3-kinesis/scripts/kinesis_producer.py
##### [NEW] lab-2.3-kinesis/scripts/kinesis_consumer.py

Python scripts as specified in the lab PDF (boto3-based producer/consumer).

**Teardown**: `terraform destroy` -- deletes stream, Firehose, dashboard.


### Phase 3: Data Warehousing (Labs 3.1 -- 3.3)

#### Lab 3.1: Redshift Cluster Setup + Security
**Branch**: `lab/3.1-redshift`
**Cost**: dc2.large single node at $0.25/hr

##### [NEW] lab-3.1-redshift/main.tf

- `aws_redshift_cluster.data_warehouse` -- dc2.large, single node, in private subnet
- `aws_redshift_subnet_group.private` -- Using private subnets from VPC module
- Cluster parameter group with SSL enforcement
- Security group rules for Redshift port 5439

**Teardown**: `terraform destroy` -- deletes cluster (skip final snapshot via `skip_final_snapshot = true`).

#### Lab 3.2: COPY Command and Spectrum
**Branch**: `lab/3.2-redshift-copy`
**Cost**: $0.25/hr (Redshift cluster)

##### [NEW] lab-3.2-redshift-copy/main.tf

- Redshift cluster (same as 3.1, or references 3.1 state)
- `aws_glue_catalog_database.spectrum` -- For external schema
- SQL scripts for COPY commands and Spectrum external tables in `sql/`

#### Lab 3.3: Table Design Optimization
**Branch**: `lab/3.3-redshift-design`
**Cost**: $0.25/hr (Redshift cluster)

##### [NEW] lab-3.3-redshift-design/main.tf

- Redshift cluster
- SQL scripts demonstrating DistKey, SortKey, compression encodings in `sql/`

**Teardown (3.1-3.3)**: `terraform destroy` on each. Cluster deletion is the primary cost saver.


### Phase 4: ETL and Data Processing (Labs 4.1 -- 4.3)

#### Lab 4.1: Glue ETL with PySpark
**Branch**: `lab/4.1-glue-etl`
**Cost**: Glue job ~$0.44/DPU-hour (runs for minutes during testing)

##### [NEW] lab-4.1-glue-etl/main.tf

- `aws_glue_job.etl_job` -- PySpark script, 2 DPU minimum
- S3 upload of PySpark script
- CloudWatch log group for Glue job logs

##### [NEW] lab-4.1-glue-etl/scripts/etl_job.py

PySpark ETL script: read from raw/, transform, write to processed/ in Parquet.

#### Lab 4.2: Schema Evolution and Versioning
**Branch**: `lab/4.2-schema-evolution`
**Cost**: Glue job ~$0.44/DPU-hour

- Glue job with schema evolution handling
- Glue Schema Registry configuration
- Test data with evolving schemas

#### Lab 4.3: CDC with DMS + Incremental Loading
**Branch**: `lab/4.3-cdc-dms`
**Cost**: DMS t3.micro ~$0.018/hr + RDS t3.micro ~$0.018/hr

##### [NEW] lab-4.3-cdc-dms/main.tf

- `aws_db_instance.source` -- RDS MySQL t3.micro, in private subnet
- `aws_dms_replication_instance.cdc` -- t3.micro
- `aws_dms_endpoint.source` / `aws_dms_endpoint.target`
- `aws_dms_replication_task.cdc_task` -- Full load + CDC

**Teardown**: `terraform destroy` -- removes DMS instance, RDS instance, endpoints.

### Phase 5: Orchestration (Labs 5.1 -- 5.2)

#### Lab 5.1: Step Functions Orchestration
**Branch**: `lab/5.1-step-functions`
**Cost**: $0.00 (Step Functions free tier: 4,000 state transitions/month)

##### [NEW] lab-5.1-step-functions/main.tf

- `aws_sfn_state_machine.pipeline` -- JSON state machine definition
- Lambda functions for each step
- IAM roles for Step Functions execution

##### [NEW] lab-5.1-step-functions/state-machines/pipeline.asl.json

#### Lab 5.2: Apache Airflow on MWAA
**Branch**: `lab/5.2-mwaa-airflow`
**Cost**: MWAA mw1.small at $0.49/hr -- most expensive lab

> [!CAUTION]
> MWAA minimum environment costs $0.49/hr (~$353/month). Deploy only when actively working on this lab and destroy immediately after.

##### [NEW] lab-5.2-mwaa-airflow/main.tf

- `aws_mwaa_environment.airflow` -- mw1.small, private subnets
- S3 bucket for DAGs
- DAG Python files in `dags/`

**Teardown**: `terraform destroy` -- critical to run immediately after lab completion.


### Phase 6: Advanced Topics (Labs 6.1 -- 6.2)


#### Lab 6.1: Delta Lake - ACID Transactions
**Branch**: `lab/6.1-delta-lake`
**Cost**: EMR m5.xlarge ~$0.10/hr (spot pricing can reduce)

##### [NEW] lab-6.1-delta-lake/main.tf

- `aws_emr_cluster.delta_lake` -- Spark with Delta Lake libraries
- Bootstrap actions to install Delta Lake
- S3 locations for Delta tables
- PySpark scripts demonstrating ACID operations

**Teardown**: `terraform destroy` -- terminates EMR cluster.

#### Lab 6.2: Lambda + DynamoDB Real-Time Analytics
**Branch**: `lab/6.2-lambda-dynamodb`
**Cost**: $0.00 (within free tier for testing volumes)

##### [NEW] lab-6.2-lambda-dynamodb/main.tf

- `aws_lambda_function.analytics_processor`
- `aws_dynamodb_table.analytics`
- `aws_apigatewayv2_api.analytics_api` (HTTP API)
- Kinesis trigger for Lambda
- CloudWatch dashboard

##### [NEW] lab-6.2-lambda-dynamodb/functions/processor.py

### Phase 7: Hands-On Challenges (C-1, C-2)

#### Challenge 1: Streaming Telemetry Project
**Branch**: `challenge/streaming-telemetry`

- Kinesis Firehose with Parquet conversion (Glue schema required)
- S3 lifecycle: Standard -> Standard-IA (30d) -> Glacier Flexible Retrieval (90d)
- Python telemetry data generator (GPS, speed, vehicle ID)
- Architecture decision document: why Firehose over Data Streams

#### Challenge 2: Telecom Analytics Warehouse
**Branch**: `challenge/telecom-warehouse`

- Redshift dc2.large single node
- `Call_Records` table with DistKey (`caller_number`) and SortKey (`call_date, region`)
- COPY command for CSV/JSON ingestion
- Spectrum external schema for cold S3 data
- Capstone query joining hot (Redshift) + cold (Spectrum) data

## Git Branching Strategy

```
main
├── lab/1.1-iam
├── lab/1.2-vpc
├── lab/1.3-s3-datalake
├── lab/2.1-glue-crawler
├── lab/2.2-datasync
├── lab/2.3-kinesis
├── lab/3.1-redshift
├── lab/3.2-redshift-copy
├── lab/3.3-redshift-design
├── lab/4.1-glue-etl
├── lab/4.2-schema-evolution
├── lab/4.3-cdc-dms
├── lab/5.1-step-functions
├── lab/5.2-mwaa-airflow
├── lab/6.1-delta-lake
├── lab/6.2-lambda-dynamodb
├── challenge/streaming-telemetry
└── challenge/telecom-warehouse
```

**Workflow per lab**:
1. `git checkout -b lab/X.X-name main`
2. Implement Terraform configs
3. `terraform init && terraform plan && terraform apply`
4. Verify and document
5. `terraform destroy` (teardown)
6. Commit all code and docs
7. Push branch (do NOT merge to main until all labs are complete)

## Execution Order

Labs must be executed in this sequence due to dependencies:

```
Phase 1 (Foundation):  1.1 -> 1.2 -> 1.3
Phase 2 (Ingestion):   2.1 -> 2.2 -> 2.3
Phase 3 (Warehouse):   3.1 -> 3.2 -> 3.3
Phase 4 (ETL):         4.1 -> 4.2 -> 4.3
Phase 5 (Orchestration): 5.1 -> 5.2
Phase 6 (Advanced):    6.1 -> 6.2
Challenges:            C-1, C-2 (after all labs)
```

> [!NOTE]
> Some labs in later phases may re-provision foundation resources (VPC, IAM, S3) locally rather than depending on earlier lab state. This ensures each lab branch is independently deployable and destroyable.

## Verification Plan

### Automated Tests

Each lab includes:
- `terraform validate` -- syntax and configuration validation
- `terraform plan` -- dry-run to verify expected resources
- Post-apply verification via `terraform output` and AWS CLI commands (e.g., `aws s3 ls`, `aws iam list-roles`)
- Cost check: `aws ce get-cost-and-usage` after each lab session

### Manual Verification

- AWS Console spot-checks for resource creation
- Functional tests (e.g., upload file to S3, run Glue crawler, send Kinesis events)
- Cost verification in AWS Billing Dashboard after teardown

### Teardown Verification

Every lab ends with:
```bash
terraform destroy -auto-approve
aws ce get-cost-and-usage \
  --time-period Start=$(date -d 'today' +%Y-%m-%d),End=$(date -d 'tomorrow' +%Y-%m-%d) \
  --granularity DAILY \
  --metrics BlendedCost
```
