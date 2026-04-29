# Lab 3.1 — Redshift Cluster Setup and Security

## Objectives

- Provision a single-node Redshift dc2.large cluster inside a private VPC
- Enforce SSL connections via a custom parameter group
- Enable audit logging and enhanced VPC routing
- Attach an IAM role to enable COPY from S3 and Spectrum queries

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Security** | Not publicly accessible; SSL required; encrypted at rest; audit logs to S3 |
| **Cost Optimization** | Single-node; skip_final_snapshot; destroy immediately when done |
| **Operational Excellence** | IAM role attached; audit logging enabled; IaC with all parameters exposed |

## Architecture

```
VPC 10.0.0.0/16
  Private subnets (us-east-1a, us-east-1b)
    Redshift Cluster (dc2.large, single-node)
      - Database: datawarehouse
      - Port: 5439
      - SSL: required
      - Encryption: AES-256
      - Enhanced VPC routing: ON
      - Audit logs: s3://data-lake-prod-logs-<account_id>/redshift-audit-logs/
```

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
# Set aws_account_id and redshift_master_password

terraform init
terraform validate
terraform plan
terraform apply
```

> **WARNING**: This lab costs $0.25/hr. Run `terraform destroy` as soon as you
> complete the lab objectives.

## Connect to Redshift

```bash
# Get connection details
terraform output redshift_endpoint

# Using psql (install postgresql client)
psql -h <endpoint> -p 5439 -U admin -d datawarehouse

# Or use the Redshift Query Editor v2 in the AWS Console
```

## Verify Security Settings

```bash
# Check SSL requirement
aws redshift describe-cluster-parameters \
  --parameter-group-name aws-progressive-labs-lab-pg \
  --query "Parameters[?ParameterName=='require_ssl']"

# Check cluster is NOT publicly accessible
aws redshift describe-clusters \
  --cluster-identifier aws-progressive-labs-dw \
  --query "Clusters[0].PubliclyAccessible"
```

## Teardown

```bash
terraform destroy -auto-approve
# Verify cluster is deleted to stop billing:
aws redshift describe-clusters --cluster-identifier aws-progressive-labs-dw 2>&1
```
