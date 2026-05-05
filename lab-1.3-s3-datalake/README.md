# Lab 1.3: S3 Data Lake Foundation

## Objectives

- Provision a governed, encrypted, versioned S3 data lake
- Apply lifecycle policies for cost-effective storage tiering
- Enforce HTTPS-only access and deny unencrypted uploads at the bucket-policy level
- Enable CloudTrail data-event auditing for all S3 object operations
- Understand the zone architecture: raw → processed → curated → archive

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Security** | SSE-AES256, public access block, SSL-only policy, deny unencrypted uploads |
| **Reliability** | Versioning enabled; access logging to separate bucket |
| **Cost Optimization** | Lifecycle: processed→Glacier 90d; temp→delete 1d; archive→Deep Archive 30d |
| **Operational Excellence** | CloudTrail data events; folder prefix structure; IaC tagging |

## Architecture

```
S3 Buckets
----------
data-lake-prod-<account_id>
  raw/            <-- landing zone for raw ingestion
  processed/      <-- cleaned, partitioned data (Glacier after 90 days)
  curated/        <-- business-ready datasets
  temp/           <-- scratch space (auto-deleted after 1 day)
  archive/        <-- long-term cold storage (Deep Archive after 30 days)

data-lake-prod-logs-<account_id>
  s3-access-logs/ <-- server access logs
  cloudtrail/     <-- CloudTrail data event logs

Policies & Controls
-------------------
- Versioning: Enabled
- SSE: AES256 with bucket key
- Public access: Fully blocked (all 4 settings)
- Bucket policy: Deny HTTP; deny unencrypted PutObject; allow IAM roles
- Lifecycle: 3 rules (processed, temp, archive)
- CloudTrail: Read + Write data events on main bucket
```

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
# Set aws_account_id

terraform init
terraform validate
terraform plan
terraform apply
```

## Verify

```bash
# List bucket contents
aws s3 ls s3://data-lake-prod-$(terraform output -raw data_lake_bucket_name | cut -d- -f4-)/ --recursive

# Confirm versioning
aws s3api get-bucket-versioning --bucket $(terraform output -raw data_lake_bucket_name)

# Confirm encryption
aws s3api get-bucket-encryption --bucket $(terraform output -raw data_lake_bucket_name)

# Test upload (should succeed with SSE)
aws s3 cp /tmp/test.txt s3://$(terraform output -raw data_lake_bucket_name)/raw/test.txt \
  --sse AES256
```

## Lifecycle Summary

| Prefix | Rule | Trigger |
|--------|------|---------|
| `processed/` | Transition to GLACIER_IR (Instant Retrieval) | After 90 days |
| `processed/` | Transition to DEEP_ARCHIVE | After 180 days |
| `temp/` | Permanent delete | After 1 day |
| `archive/` | Transition to GLACIER_IR (Instant Retrieval) | After 1 day |
| `archive/` | Transition to DEEP_ARCHIVE | After 30 days |
| `archive/` | Permanent delete | After 2555 days (~7 years) |

## Teardown

```bash
# Empty buckets first (lifecycle won't do it immediately)
aws s3 rm s3://$(terraform output -raw data_lake_bucket_name) --recursive
aws s3 rm s3://$(terraform output -raw logs_bucket_name) --recursive

terraform destroy -auto-approve
# Cost impact: negligible (test data is <1 KB)
```
