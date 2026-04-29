locals {
  bucket_name = "data-lake-prod-${var.aws_account_id}"
}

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

# --- RDS MySQL source (binlog CDC enabled) ---

resource "aws_db_subnet_group" "source" {
  name       = "${var.project_name}-rds-subnet-group"
  subnet_ids = module.vpc.private_subnet_id_list
}

resource "aws_db_parameter_group" "mysql_cdc" {
  name   = "${var.project_name}-mysql-cdc"
  family = "mysql8.0"

  parameter {
    name  = "binlog_format"
    value = "ROW"
  }

  parameter {
    name         = "binlog_row_image"
    value        = "Full"
    apply_method = "pending-reboot"
  }
}

resource "aws_db_instance" "source" {
  identifier             = "${var.project_name}-cdc-source"
  engine                 = "mysql"
  engine_version         = "8.0"
  instance_class         = "db.t3.micro"
  allocated_storage      = 20
  db_name                = "sourcedb"
  username               = var.rds_master_username
  password               = var.rds_master_password
  db_subnet_group_name   = aws_db_subnet_group.source.name
  vpc_security_group_ids = [module.security_groups.private_db_sg_id]
  parameter_group_name   = aws_db_parameter_group.mysql_cdc.name
  publicly_accessible    = false
  skip_final_snapshot    = true
  deletion_protection    = false
  backup_retention_period = 1
  storage_encrypted      = true

  tags = { Name = "${var.project_name}-cdc-source" }
}

# --- DMS replication instance ---

resource "aws_dms_replication_subnet_group" "lab" {
  replication_subnet_group_id          = "${var.project_name}-dms-subnet-group"
  replication_subnet_group_description = "DMS replication subnet group"
  subnet_ids                           = module.vpc.private_subnet_id_list
}

resource "aws_dms_replication_instance" "cdc" {
  replication_instance_id    = "${var.project_name}-dms-instance"
  replication_instance_class = "dms.t3.micro"
  allocated_storage          = 20
  publicly_accessible        = false
  multi_az                   = false
  replication_subnet_group_id = aws_dms_replication_subnet_group.lab.id
  vpc_security_group_ids     = [module.security_groups.private_compute_sg_id]

  tags = { Name = "${var.project_name}-dms-instance" }
}

# --- DMS endpoints ---

resource "aws_dms_endpoint" "source" {
  endpoint_id   = "${var.project_name}-source-endpoint"
  endpoint_type = "source"
  engine_name   = "mysql"
  username      = var.rds_master_username
  password      = var.rds_master_password
  server_name   = aws_db_instance.source.address
  port          = 3306
  database_name = "sourcedb"

  tags = { Name = "${var.project_name}-dms-source" }
}

resource "aws_dms_endpoint" "target" {
  endpoint_id               = "${var.project_name}-target-endpoint"
  endpoint_type             = "target"
  engine_name               = "s3"
  service_access_role       = module.iam.data_engineer_role_arn

  s3_settings {
    bucket_name             = local.bucket_name
    bucket_folder           = "cdc-output"
    compression_type        = "GZIP"
    date_partition_enabled  = true
    date_partition_sequence = "YYYYMMDD"
    include_op_for_full_load = true
    cdc_path                = "cdc-changes"
  }

  tags = { Name = "${var.project_name}-dms-target" }
}

# --- DMS replication task (full load + CDC) ---

resource "aws_dms_replication_task" "cdc_task" {
  replication_task_id      = "${var.project_name}-cdc-task"
  replication_instance_arn = aws_dms_replication_instance.cdc.replication_instance_arn
  source_endpoint_arn      = aws_dms_endpoint.source.endpoint_arn
  target_endpoint_arn      = aws_dms_endpoint.target.endpoint_arn
  migration_type           = "full-load-and-cdc"

  table_mappings = jsonencode({
    rules = [{
      rule-type = "selection"
      rule-id   = "1"
      rule-name = "include-all-tables"
      object-locator = {
        schema-name = "sourcedb"
        table-name  = "%"
      }
      rule-action = "include"
    }]
  })

  replication_task_settings = jsonencode({
    TargetMetadata = {
      TargetSchema   = ""
      SupportLobs    = true
      FullLobMode    = false
      LobChunkSize   = 64
    }
    FullLoadSettings = {
      TargetTablePrepMode = "DROP_AND_CREATE"
    }
    Logging = {
      EnableLogging = true
    }
  })
}
