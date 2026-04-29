# Lab 1.1 — IAM Setup for Data Engineering

## Objectives

- Create IAM roles with least-privilege policies for each data platform service
- Enforce encryption at the policy level (deny unencrypted S3 uploads)
- Understand trust policies and service-to-service authorization

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Security** | Least-privilege roles; custom deny-unencrypted policy |
| **Operational Excellence** | All roles managed as IaC; output ARNs for downstream labs |

## Architecture

```
IAM Roles Created
-----------------
aws-progressive-labs-data-engineer-role     (EC2 trust)
aws-progressive-labs-glue-service-role      (Glue trust)
aws-progressive-labs-lambda-execution-role  (Lambda trust)
aws-progressive-labs-redshift-role          (Redshift trust)
aws-progressive-labs-analyst-readonly-role  (EC2 trust)
aws-progressive-labs-firehose-delivery-role (Firehose trust)
aws-progressive-labs-step-functions-role    (States trust)

Custom Policy
-------------
aws-progressive-labs-datalake-bucket-access
  - Allow: s3:GetObject/PutObject/DeleteObject/ListBucket on data-lake-*
  - Deny:  s3:PutObject without SSE header
```

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
# Set aws_account_id in terraform.tfvars

terraform init
terraform validate
terraform plan
terraform apply
```

## Verify

```bash
aws iam list-roles --query "Roles[?contains(RoleName,'aws-progressive-labs')].[RoleName,Arn]" --output table
aws iam get-policy --policy-arn $(terraform output -raw datalake_bucket_access_policy_arn)
```

## Teardown

```bash
terraform destroy -auto-approve
# Cost impact: $0.00 — IAM resources are free
```
