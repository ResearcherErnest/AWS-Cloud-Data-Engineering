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

```mermaid
flowchart TB
    subgraph VPC["VPC 10.0.0.0/16"]
        subgraph Private["Private Subnets (us-east-1a / 1b)"]
            RS["Redshift dc2.large\ndatawarehouse : 5439\nSSL required | AES-256 Encrypted\nEnhanced VPC Routing ON"]
        end
    end
    IAM["IAM Role\nredshift-role\n(S3 ReadOnly + Glue)"]
    S3L["S3 Logs Bucket\nredshift-audit-logs/"]
    IAM -->|attached to cluster| RS
    RS -->|audit logs streamed| S3L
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
