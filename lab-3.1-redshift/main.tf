module "iam" {
  source       = "../modules/iam"
  project_name = var.project_name
}

module "vpc" {
  source       = "../modules/vpc"
  project_name = var.project_name
  aws_region   = var.aws_region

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
}

# --- Redshift parameter group (enforce SSL) ---

resource "aws_redshift_parameter_group" "lab" {
  name   = "${var.project_name}-lab-pg"
  family = "redshift-1.0"

  parameter {
    name  = "require_ssl"
    value = "true"
  }

  parameter {
    name  = "enable_user_activity_logging"
    value = "true"
  }
}

# --- Redshift subnet group ---

resource "aws_redshift_subnet_group" "private" {
  name       = "${var.project_name}-redshift-subnet-group"
  subnet_ids = module.vpc.private_subnet_id_list
  description = "Private subnets for Redshift cluster"
}

# --- Redshift cluster ---

resource "aws_redshift_cluster" "data_warehouse" {
  cluster_identifier        = "${var.project_name}-dw"
  database_name             = "analytics"
  master_username           = var.redshift_master_username
  master_password           = var.redshift_master_password
  node_type                 = var.redshift_node_type
  number_of_nodes           = var.redshift_number_of_nodes
  cluster_type              = var.redshift_number_of_nodes == 1 ? "single-node" : "multi-node"
  cluster_subnet_group_name = aws_redshift_subnet_group.private.name
  vpc_security_group_ids    = [module.security_groups.private_db_sg_id]
  cluster_parameter_group_name = aws_redshift_parameter_group.lab.name
  iam_roles                 = [module.iam.redshift_role_arn]

  publicly_accessible                  = false
  encrypted                            = true
  skip_final_snapshot                  = true
  enhanced_vpc_routing                 = true
  automated_snapshot_retention_period  = 2

  tags = { Name = "${var.project_name}-dw" }
}

# --- Redshift CloudWatch logging (separate resource replaces deprecated inline block) ---

resource "aws_redshift_logging" "data_warehouse" {
  cluster_identifier   = aws_redshift_cluster.data_warehouse.cluster_identifier
  log_destination_type = "cloudwatch"
  log_exports          = ["connectionlog", "userlog", "useractivitylog"]
}
