# AWS Data Engineering: Progressive Labs (Terraform IaC)

Infrastructure-as-Code implementation of 16 AWS data engineering labs and 2 capstone challenges.
All resources are managed by Terraform and follow the AWS Well-Architected Framework.

> **Cost model:** nothing runs between sessions. Each lab is deployed with
> `terraform apply`, completed, and torn down with `terraform destroy` — so idle
> cost is **$0.00 only once a lab is destroyed**. While a lab is up you pay its
> hourly rate in full (see the table below); several are far from free, and
> Lab 5.2 alone is ~$0.54/hr. Destroy every lab before you walk away.

## Repository Branches

Each lab lives on its own branch. `main` is the default branch and holds only the
shared `modules/`, this README, and the implementation plan — **the lab code is
not merged into it**. Check out the branch for the lab you want (see the table).

## Prerequisites

| Tool | Minimum version |
|------|----------------|
| Terraform | 1.5+ |
| AWS CLI | 2.x, configured (`aws configure`) |
| Python | 3.9+ (for producer/consumer scripts) |
| boto3 | latest |

```bash
aws sts get-caller-identity   # verify identity before running any lab
```

## Lab Inventory

| # | Lab | Branch | Key Services | $/hr |
|---|-----|--------|-------------|------|
| 1.1 | IAM Setup for Data Engineering | `lab/1.1-iam` | IAM | $0.00 |
| 1.2 | VPC, Subnets, Network Setup | `lab/1.2-vpc` | VPC, NAT GW | $0.045 |
| 1.3 | S3 Data Lake Foundation | `lab/1.3-s3-datalake` | S3, CloudTrail | $0.00 |
| 2.1 | Glue Data Crawler and Catalog | `lab/2.1-glue-crawler` | Glue, Athena | $0.00 |
| 2.2 | DataSync Batch Ingestion | `lab/2.2-datasync` | DataSync, EC2 | $0.02 |
| 2.3 | Kinesis Real-Time Streaming | `lab/2.3-kinesis` | Kinesis, Firehose | $0.06 |
| 3.1 | Redshift Cluster Setup + Security | `lab/3.1-redshift` | Redshift | $0.25 |
| 3.2 | COPY Command + Spectrum | `lab/3.2-redshift-copy` | Redshift, Spectrum | $0.25 |
| 3.3 | Table Design (DistKey, SortKey) | `lab/3.3-redshift-design` | Redshift | $0.25 |
| 4.1 | Glue ETL with PySpark | `lab/4.1-glue-etl` | Glue | $0.44 |
| 4.2 | Schema Evolution and Versioning | `lab/4.2-schema-evolution` | Glue, Schema Registry | $0.44 |
| 4.3 | CDC with DMS + Incremental Loading | `lab/4.3-cdc-dms` | DMS, RDS | $0.05 |
| 5.1 | Step Functions Orchestration | `lab/5.1-step-functions` | Step Functions, Lambda | $0.00 |
| 5.2 | Apache Airflow on MWAA | `lab/5.2-mwaa-airflow` | MWAA, Glue | **$0.54** |
| 6.1 | Delta Lake — ACID Transactions | `lab/6.1-delta-lake` | EMR | $0.10 |
| 6.2 | Lambda + DynamoDB Real-Time Analytics | `lab/6.2-lambda-dynamodb` | Lambda, DynamoDB, API GW | $0.00 |
| C-1 | **Challenge**: Streaming Telemetry | `challenge/streaming-telemetry` | Kinesis Firehose, Glue | $0.02 |
| C-2 | **Challenge**: Telecom Analytics Warehouse | `challenge/telecom-warehouse` | Redshift, Spectrum | $0.25 |

## Repository Layout

```
AWS/
├── modules/                     # Shared Terraform modules
│   ├── vpc/
│   ├── iam/
│   ├── s3-datalake/
│   └── security-groups/
├── lab-1.1-iam/
├── lab-1.2-vpc/
├── lab-1.3-s3-datalake/
├── lab-2.1-glue-crawler/
├── lab-2.2-datasync/
├── lab-2.3-kinesis/
├── lab-3.1-redshift/
├── lab-3.2-redshift-copy/
├── lab-3.3-redshift-design/
├── lab-4.1-glue-etl/
├── lab-4.2-schema-evolution/
├── lab-4.3-cdc-dms/
├── lab-5.1-step-functions/
├── lab-5.2-mwaa-airflow/
├── lab-6.1-delta-lake/
├── lab-6.2-lambda-dynamodb/
├── challenge-streaming-telemetry/
└── challenge-telecom-warehouse/
```

## Standard Workflow per Lab

```bash
git checkout lab/X.X-name
cd lab-X.X-name/
cp terraform.tfvars.example terraform.tfvars
# review terraform.tfvars — most labs work with the defaults as-is

terraform init
terraform validate
terraform plan          # free; always read this before applying
terraform apply

# --- complete the lab objectives ---

terraform destroy -auto-approve
```

## Cost-Control Reminders

| Lab | Risk | Mitigation |
|-----|------|-----------|
| 1.2 | NAT Gateway $0.045/hr | `enable_nat_gateway = false` by default |
| 3.1–3.3 | Redshift $0.25/hr | Destroy immediately after each session |
| **5.2** | **MWAA $0.49/hr + NAT $0.045/hr = ~$0.54/hr (~$390/mo).** Billing starts at `CREATING`, and the 25-min provisioning wait is billable. MWAA cannot be paused. | Destroy within minutes of finishing. Verify with `aws mwaa list-environments` |
| 6.1 | EMR varies | Use spot instances; destroy immediately |

Any lab that builds a NAT Gateway adds $0.045/hr on top of its headline rate, and
an Elastic IP that is allocated but unassociated bills ~$0.005/hr even after the
NAT is gone. After every teardown:

```bash
aws ec2 describe-addresses --query 'Addresses[?AssociationId==null].AllocationId'
```

Set an AWS Budgets alert before starting Lab 5.2 or Labs 3.1–3.3.

## Tagging Strategy

All resources carry these tags via provider `default_tags`:

```
Project=aws-progressive-labs  Lab=<id>  Environment=lab
ManagedBy=terraform  Owner=DataEngineering  CostCenter=Training
```

## Execution Order

```
Phase 1 — Foundation     : 1.1 → 1.2 → 1.3
Phase 2 — Ingestion      : 2.1 → 2.2 → 2.3
Phase 3 — Warehouse      : 3.1 → 3.2 → 3.3
Phase 4 — ETL            : 4.1 → 4.2 → 4.3
Phase 5 — Orchestration  : 5.1 → 5.2
Phase 6 — Advanced       : 6.1 → 6.2
Challenges               : C-1, C-2
```
