# Lab 1.2: VPC, Subnets, and Network Setup

## Objectives

- Build a multi-AZ VPC with public/private subnet segmentation
- Control egress cost with a conditional NAT Gateway toggle
- Add free S3 and DynamoDB Gateway endpoints to avoid NAT data charges
- Add Secrets Manager Interface endpoint for private subnet access without NAT
- Enforce network segmentation with three security group tiers

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Security** | Private subnets for compute/DB; SG chaining; no public IPs on private resources; Secrets Manager via private endpoint |
| **Reliability** | Private subnets in two AZs (us-east-1a, 1b) for HA |
| **Cost Optimization** | S3/DynamoDB Gateway endpoints eliminate NAT data fees; Secrets Manager endpoint avoids NAT charges for secret retrieval |

## Architecture

```
us-east-1
  VPC 10.0.0.0/16
    Public  subnet 10.0.1.0/24 (us-east-1a)  <-- IGW
    Private subnet 10.0.2.0/24 (us-east-1a)  <-- NAT GW (optional)
    Private subnet 10.0.3.0/24 (us-east-1b)  <-- NAT GW (optional)

  Security Groups
    sg-public-nat       (HTTPS inbound from VPC CIDR, all egress)
    sg-private-compute  (self + from public-nat; all egress)
    sg-private-db       (MySQL 3306, PG 5432, Redshift 5439 from compute)

  VPC Endpoints (Gateway, free)
    com.amazonaws.us-east-1.s3
    com.amazonaws.us-east-1.dynamodb

  VPC Endpoints (Interface, ~$7/month each)
    com.amazonaws.us-east-1.secretsmanager
```

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
# Set aws_account_id; set enable_nat_gateway = true for private subnet internet access

terraform init
terraform validate
terraform plan
terraform apply
```

## Verify

```bash
aws ec2 describe-vpcs --filters "Name=tag:Project,Values=aws-progressive-labs" \
  --query "Vpcs[*].[VpcId,CidrBlock]" --output table

aws ec2 describe-subnets --filters "Name=tag:Project,Values=aws-progressive-labs" \
  --query "Subnets[*].[SubnetId,CidrBlock,AvailabilityZone,MapPublicIpOnLaunch]" --output table

# Check VPC endpoints
aws ec2 describe-vpc-endpoints --filters "Name=vpc-id,Values=$(terraform output -raw vpc_id)" \
  --query "VpcEndpoints[*].[ServiceName,State]" --output table
```

## Cost

| Resource | Cost |
|----------|------|
| VPC, Subnets, IGW, Route Tables, SGs | Free |
| S3 Gateway Endpoint, DynamoDB Gateway Endpoint | Free |
| NAT Gateway (when enabled) | $0.045/hr + $0.045/GB |
| Elastic IP (when NAT enabled) | $0.005/hr when attached |
| Secrets Manager Interface Endpoint | ~$0.01/hr per AZ + $0.01/GB |

## Teardown

```bash
terraform destroy -auto-approve
# If NAT was enabled, verify EIP is released:
aws ec2 describe-addresses --query "Addresses[?AssociationId==null]"
```

## Known Variations from Lab Spec

| Item | Lab Spec | This Implementation | Reason |
|------|----------|---------------------|--------|
| `sg-public-nat` ingress source | `0.0.0.0/0` | `var.vpc_cidr` (10.0.0.0/16) | Tighter blast radius — inbound HTTPS only needed within VPC |
| S3 endpoint route table association | Private RT only | Both public and private RTs | No cost impact; enables direct S3 access from public subnet too |
| Resource naming | Exact lab names (e.g. `DataPlatformVPC`) | `${var.project_name}-*` prefix | Consistent tagging across all labs in the series |
