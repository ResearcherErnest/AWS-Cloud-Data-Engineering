module "iam" {
  source       = "../modules/iam"
  project_name = var.project_name
}

module "vpc" {
  source       = "../modules/vpc"
  project_name = var.project_name
  aws_region   = var.aws_region

  public_subnets  = { "1a" = { cidr = "10.0.1.0/24", az = "us-east-1a" } }
  private_subnets = {
    "1a" = { cidr = "10.0.2.0/24", az = "us-east-1a" }
    "1b" = { cidr = "10.0.3.0/24", az = "us-east-1b" }
  }
}

module "security_groups" {
  source       = "../modules/security-groups"
  project_name = var.project_name
  vpc_id       = module.vpc.vpc_id
}

resource "aws_redshift_parameter_group" "lab" {
  name   = "${var.project_name}-3-2-pg"
  family = "redshift-1.0"

  parameter {
    name  = "require_ssl"
    value = "true"
  }
}

resource "aws_redshift_subnet_group" "private" {
  name       = "${var.project_name}-3-2-subnet-group"
  subnet_ids = module.vpc.private_subnet_id_list
}

locals {
  cluster_type    = var.redshift_number_of_nodes > 1 ? "multi-node" : "single-node"
  number_of_nodes = var.redshift_number_of_nodes > 1 ? var.redshift_number_of_nodes : null
}

resource "aws_redshift_cluster" "data_warehouse" {
  cluster_identifier           = "${var.project_name}-dw-32"
  database_name                = "datawarehouse"
  master_username              = var.redshift_master_username
  master_password              = var.redshift_master_password
  node_type                    = var.redshift_node_type
  cluster_type                 = local.cluster_type
  number_of_nodes              = local.number_of_nodes
  cluster_subnet_group_name    = aws_redshift_subnet_group.private.name
  vpc_security_group_ids       = [module.security_groups.private_db_sg_id]
  cluster_parameter_group_name = aws_redshift_parameter_group.lab.name
  iam_roles                    = [module.iam.redshift_role_arn]
  publicly_accessible          = false
  encrypted                    = true
  skip_final_snapshot          = true
  enhanced_vpc_routing         = true
}

# --- Glue catalog database for Spectrum external schema ---

resource "aws_glue_catalog_database" "spectrum" {
  name        = "${var.project_name}_spectrum"
  description = "Glue database backing Redshift Spectrum external schema"
}
