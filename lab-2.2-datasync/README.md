# Lab 2.2: DataSync Batch Ingestion

> **Module**: CDEM02 — Data Ingestion | **Branch**: `lab/2.2-datasync`
> **Cost**: ~$0.02/hr (EC2 t3.micro) + ~$0.025/DataSync task run
> **Prerequisites**: Labs 1.1 (IAM), 1.2 (VPC), 1.3 (S3 Data Lake), 2.1 (S3 Data Lake)

---

## Learning Objectives

By the end of this lab you will:

1. Understand data transfer architectures and when to use DataSync vs DMS vs manual scripts
2. Deploy and configure AWS DataSync locations (source + destination)
3. Configure automated sync tasks with scheduling
4. Monitor transfer progress and verify data integrity via checksums
5. Test incremental sync to prove only changed files are copied

---

## Architecture

```mermaid
flowchart LR
    subgraph EC2["EC2 (Simulated On-Prem)"]
        SRV[datasync-test-server\nt2.micro · private-subnet-1b]
    end

    subgraph S3["S3: data-lake-prod-ACCOUNT_ID"]
        RAW["raw/\ncustomer_master.csv\nsales_history.csv\ntransaction_log.csv"]
        PROC["processed/\n(synced files)"]
    end

    subgraph DS["AWS DataSync"]
        SRC[Source Location\nonprem-s3-raw-location]
        DST[Destination Location\naws-s3-processed-location]
        TASK[Sync Task\nraw-to-processed-sync\nDaily 03:00 UTC]
        SRC --> TASK --> DST
    end

    subgraph MON["Monitoring"]
        CW[CloudWatch\nLog Group + Alarm]
        SNS[SNS Topic\ndatasync-notifications]
        CW --> SNS
    end

    RAW --> SRC
    DST --> PROC
    TASK --> CW
```

---

## AWS Well-Architected Framework Pillars

| Pillar | How this lab addresses it |
|---|---|
| **Reliability** | Checksum-based data integrity verification; auto-retry on network failure |
| **Operational Excellence** | Fully automated via IaC; scheduled daily syncs; CloudWatch logging |
| **Security** | IAM role scoped to DataSync service; S3 access via dedicated role only |
| **Cost Optimization** | EC2 t3.micro; DataSync only charges per-GB transferred; terminate EC2 after lab |
| **Performance Efficiency** | DataSync uses parallel multi-part transfers; only syncs changed files |

---

## Resources Created

| Resource | Name | Cost |
|---|---|---|
| EC2 Instance | `aws-progressive-labs-datasync-test-server` (t3.micro — narrative only) | $0.0117/hr |
| IAM Role | `aws-progressive-labs-datasync-s3-role` | Free |
| IAM Instance Profile | `aws-progressive-labs-datasync-agent-profile` | Free |
| DataSync Source Location | `raw/` folder in data lake bucket | Free |
| DataSync Destination Location | `processed/` folder | Free |
| DataSync Task | `aws-progressive-labs-raw-to-processed` | ~$0.025/run |
| S3 Objects (3 CSVs) | `raw/customer_master.csv` etc. | Negligible |
| CloudWatch Log Group | `/aws/datasync/aws-progressive-labs` | Free (7-day retention) |
| SNS Topic | `aws-progressive-labs-datasync-alerts` | Free |
| CloudWatch Alarm | `aws-progressive-labs-datasync-task-failure` | Free |

---

## Step-by-Step Instructions

### Step 1: Copy `terraform.tfvars.example` → `terraform.tfvars`

```bash
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars` and fill in your values:

```hcl
aws_account_id    = "123456789012"       # your 12-digit AWS account ID
ec2_key_pair_name = "my-key"             # optional, leave "" if not needed
sns_email         = "you@example.com"    # optional, receive failure alerts
```

### Step 2: Generate sample data (if not already done)

```bash
python scripts/generate_dummy_data.py --customers 20 --incremental 5
```

This creates 6 CSV files in the `data/` directory.

### Step 3: Initialize and apply

```bash
terraform init
terraform plan
terraform apply
```

Terraform will:
- Provision the EC2 test server in `us-east-1b`
- Upload 3 CSV files to `s3://data-lake-prod-<ACCOUNT_ID>/raw/`
- Create DataSync source + destination locations
- Create and schedule the DataSync sync task
- Create CloudWatch alarm + SNS topic

### Step 4: Run the DataSync task manually (first test)

```bash
# Get the task ARN from Terraform output
TASK_ARN=$(terraform output -raw datasync_task_arn)

# Start the task
aws datasync start-task-execution --task-arn "$TASK_ARN"
```

Or from the AWS Console: **DataSync → Tasks → raw-to-processed-sync → Start**.

Expected result: `customer_master.csv`, `sales_history.csv`, `transaction_log.csv` appear in `s3://.../processed/`.

### Step 5: Verify in S3

```bash
BUCKET="data-lake-prod-$(terraform output -raw aws_account_id 2>/dev/null || echo '<ACCOUNT_ID>')"
aws s3 ls "s3://${BUCKET}/processed/"
```

### Step 6: Test incremental sync

```bash
# Upload the new_customers file (simulates new on-prem data arriving)
aws s3 cp data/new_customers.csv "s3://${BUCKET}/raw/"

# Start a second task execution
aws datasync start-task-execution --task-arn "$TASK_ARN"
```

Expected: Only `new_customers.csv` is copied — the 3 existing files are **skipped**.

### Step 7: Subscribe to failure alerts (if sns_email was set)

Check your inbox for an AWS confirmation email titled **"AWS Notification - Subscription Confirmation"** and click the link to activate.

### Step 8: Validate with Athena

Run the queries in `sql/verify_synced_data.sql` in the Athena console.

---

## Key Variables

| Variable | Default | Description |
|---|---|---|
| `aws_region` | `us-east-1` | AWS region |
| `project_name` | `aws-progressive-labs` | Prefix for all resource names |
| `aws_account_id` | — | **Required** — your 12-digit account ID |
| `ec2_key_pair_name` | `""` | Optional EC2 key pair for SSH |
| `sns_email` | `""` | Optional email for failure alerts |

---

## Outputs

| Output | Description |
|---|---|
| `datasync_task_arn` | Full ARN of the sync task |
| `datasync_task_id` | Task ID for monitoring |
| `test_server_instance_id` | EC2 instance ID |
| `sns_topic_arn` | SNS topic ARN |
| `cloudwatch_alarm_arn` | CloudWatch alarm ARN |
| `cloudwatch_log_group_name` | Log group for task logs |
| `s3_raw_data_keys` | S3 keys of uploaded sample files |

---

## Teardown

See [`teardown.md`](teardown.md) for full teardown steps.

Quick teardown:
```bash
terraform destroy -auto-approve
```
