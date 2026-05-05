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
  Policies: AmazonS3FullAccess, AWSGlueConsoleFullAccess, AmazonRedshiftFullAccess,
            AmazonEMRFullAccessPolicy_v2, AmazonKinesisFullAccess,
            AWSLambda_FullAccess, CloudWatchLogsFullAccess,
            DataLakeBucketAccessPolicy (custom)

aws-progressive-labs-glue-service-role      (Glue trust)
  Policies: AWSGlueServiceRole, AmazonS3FullAccess, CloudWatchLogsFullAccess,
            SecretsManagerReadWrite, DataLakeBucketAccessPolicy (custom)

aws-progressive-labs-lambda-execution-role  (Lambda trust)
  Policies: AWSLambdaBasicExecutionRole, AmazonS3FullAccess,
            AmazonDynamoDBFullAccess, AmazonKinesisFullAccess,
            SecretsManagerReadWrite

aws-progressive-labs-redshift-role          (Redshift trust)
  Policies: AmazonS3FullAccess, CloudWatchLogsFullAccess

aws-progressive-labs-analyst-readonly-role  (EC2 trust)
  Policies: AmazonAthenaFullAccess, AmazonRedshiftReadOnlyAccess,
            AmazonS3ReadOnlyAccess

aws-progressive-labs-firehose-delivery-role (Firehose trust)
aws-progressive-labs-step-functions-role    (States trust)

Custom Policy
-------------
DataLakeBucketAccessPolicy
  - Allow: s3:ListBucket, s3:GetBucketLocation on arn:aws:s3:::data-lake-*
  - Allow: s3:GetObject, s3:PutObject, s3:DeleteObject on arn:aws:s3:::data-lake-*/*
  - Deny:  s3:PutObject without AES256 server-side encryption (compliance)
```

## Known Policy Name Issues (resolved)

| Lab-Specified Name | Actual AWS Managed Policy | Resolution |
|---|---|---|
| `AWSGlueFullAccess` | Does not exist | Use `AWSGlueConsoleFullAccess` |
| `AWSLambdaFullAccess` | Deprecated/removed | Use `AWSLambda_FullAccess` |
| `AmazonQuickSightReadOnlyAccess` | Not an AWS managed policy | Omitted; QuickSight access is managed within QuickSight |
| `DataLakeBucketAccessPolicy` (create) | Already existed in account | Added Terraform `import` block to adopt it |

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

## Documentation

See (`Lab_1_1_IAM_Setup.txt)[lab-1.1-iam\README.md]` for a full record of all created roles, ARNs, and
policy assignments as required by the lab specification.

## Teardown

```bash
terraform destroy -auto-approve
# Cost impact: $0.00 — IAM resources are free
# WARNING: Do not destroy before completing Labs 1.2 and 1.3 — roles are reused there
```
