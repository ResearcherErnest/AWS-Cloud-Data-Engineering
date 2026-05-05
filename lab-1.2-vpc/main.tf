module "vpc" {
  source = "../modules/vpc"

  project_name       = var.project_name
  aws_region         = var.aws_region
  vpc_cidr           = var.vpc_cidr
  enable_nat_gateway = var.enable_nat_gateway

  public_subnets = {
    "1a" = { cidr = "10.0.1.0/24", az = "us-east-1a" }
  }

  private_subnets = {
    "1a" = { cidr = "10.0.2.0/24", az = "us-east-1a" }
    "1b" = { cidr = "10.0.3.0/24", az = "us-east-1b" }
  }
}

module "security_groups" {
  source       = "../modules/security-groups"
  project_name = var.project_name
  vpc_id       = module.vpc.vpc_id
  vpc_cidr     = var.vpc_cidr
}

# Secrets Manager Interface Endpoint — allows private subnets to reach
# Secrets Manager without traversing the internet via NAT Gateway
resource "aws_vpc_endpoint" "secretsmanager" {
  vpc_id              = module.vpc.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.secretsmanager"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = module.vpc.private_subnet_id_list
  security_group_ids  = [module.security_groups.private_compute_sg_id]
  private_dns_enabled = true

  tags = { Name = "${var.project_name}-vpce-secretsmanager" }
}
