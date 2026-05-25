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

  public_subnets = { "1a" = { cidr = "10.0.1.0/24", az = "us-east-1a" } }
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
  count      = var.enable_real_dms ? 1 : 0
  name       = "${var.project_name}-rds-subnet-group"
  subnet_ids = module.vpc.private_subnet_id_list
}

resource "aws_db_parameter_group" "mysql_cdc" {
  count  = var.enable_real_dms ? 1 : 0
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
  count                   = var.enable_real_dms ? 1 : 0
  identifier              = "${var.project_name}-cdc-source"
  engine                  = "mysql"
  engine_version          = "8.0"
  instance_class          = "db.t3.micro"
  allocated_storage       = 20
  db_name                 = "sourcedb"
  username                = var.rds_master_username
  password                = var.rds_master_password
  db_subnet_group_name    = aws_db_subnet_group.source[0].name
  vpc_security_group_ids  = [module.security_groups.private_db_sg_id]
  parameter_group_name    = aws_db_parameter_group.mysql_cdc[0].name
  publicly_accessible     = false
  skip_final_snapshot     = true
  deletion_protection     = false
  backup_retention_period = 1
  storage_encrypted       = true

  tags = { Name = "${var.project_name}-cdc-source" }
}

# --- DMS prerequisite IAM roles ---

# AWS requires this role to exist with this exact name before DMS can manage VPC resources
resource "aws_iam_role" "dms_vpc_role" {
  count = var.enable_real_dms ? 1 : 0
  name  = "dms-vpc-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "dms.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "dms_vpc_policy" {
  count      = var.enable_real_dms ? 1 : 0
  role       = aws_iam_role.dms_vpc_role[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonDMSVPCManagementRole"
}

# DMS S3 target role must trust dms.amazonaws.com to write CDC output to S3.
resource "aws_iam_role" "dms_s3_role" {
  count = var.enable_real_dms ? 1 : 0
  name  = "${var.project_name}-dms-s3-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "dms.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "dms_s3_policy" {
  count      = var.enable_real_dms ? 1 : 0
  role       = aws_iam_role.dms_s3_role[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3FullAccess"
}

# --- DMS replication instance ---

resource "aws_dms_replication_subnet_group" "lab" {
  count                                = var.enable_real_dms ? 1 : 0
  depends_on                           = [aws_iam_role_policy_attachment.dms_vpc_policy]
  replication_subnet_group_id          = "${var.project_name}-dms-subnet-group"
  replication_subnet_group_description = "DMS replication subnet group"
  subnet_ids                           = module.vpc.private_subnet_id_list
}

resource "aws_dms_replication_instance" "cdc" {
  count                       = var.enable_real_dms ? 1 : 0
  replication_instance_id     = "${var.project_name}-dms-instance"
  replication_instance_class  = "dms.t3.micro"
  engine_version              = "3.6.1"
  allocated_storage           = 50
  publicly_accessible         = false
  multi_az                    = false
  replication_subnet_group_id = aws_dms_replication_subnet_group.lab[0].id
  vpc_security_group_ids      = [module.security_groups.private_compute_sg_id]

  tags = { Name = "${var.project_name}-dms-instance" }
}

# --- DMS endpoints ---

resource "aws_dms_endpoint" "source" {
  count         = var.enable_real_dms ? 1 : 0
  endpoint_id   = "${var.project_name}-source-endpoint"
  endpoint_type = "source"
  engine_name   = "mysql"
  username      = var.rds_master_username
  password      = var.rds_master_password
  server_name   = aws_db_instance.source[0].address
  port          = 3306
  database_name = "sourcedb"

  tags = { Name = "${var.project_name}-dms-source" }
}

resource "aws_dms_endpoint" "target" {
  count         = var.enable_real_dms ? 1 : 0
  endpoint_id   = "${var.project_name}-target-endpoint"
  endpoint_type = "target"
  engine_name   = "s3"

  s3_settings {
    service_access_role_arn  = aws_iam_role.dms_s3_role[0].arn
    bucket_name              = local.bucket_name
    bucket_folder            = "cdc/orders"
    compression_type         = "GZIP"
    data_format              = "parquet"
    date_partition_enabled   = true
    date_partition_sequence  = "YYYYMMDD"
    include_op_for_full_load = true
    cdc_path                 = "cdc/orders/changes"
  }

  tags = { Name = "${var.project_name}-dms-target" }
}

# --- DMS replication task (full load + CDC) ---
# aws_dms_replication_task is replaced with null_resource + AWS CLI because
# provider v5.x strips TimestampColumnName from its internal settings struct
# before calling the API, and AWS DMS now rejects the resulting empty default.

resource "null_resource" "dms_cdc_task" {
  count = var.enable_real_dms ? 1 : 0

  triggers = {
    task_id              = "${var.project_name}-cdc-task"
    replication_instance = aws_dms_replication_instance.cdc[0].replication_instance_arn
    source_endpoint      = aws_dms_endpoint.source[0].endpoint_arn
    target_endpoint      = aws_dms_endpoint.target[0].endpoint_arn
  }

  provisioner "local-exec" {
    # Use working_dir so we can reference the script by bare filename; avoids
    # Windows path-with-spaces quoting issues when cmd.exe re-escapes arguments.
    # boto3 calls the DMS API directly, bypassing the provider bug that strips
    # TimestampColumnName from the settings struct before every API call.
    working_dir = path.module
    command     = "python dms_create_task.py ${var.project_name}-cdc-task ${aws_dms_replication_instance.cdc[0].replication_instance_arn} ${aws_dms_endpoint.source[0].endpoint_arn} ${aws_dms_endpoint.target[0].endpoint_arn} ${var.aws_region}"
  }
}

# Read the task ARN back after creation for use in outputs.
data "external" "dms_task" {
  count      = var.enable_real_dms ? 1 : 0
  depends_on = [null_resource.dms_cdc_task]
  program = [
    "powershell", "-NoProfile", "-Command",
    "$null = [Console]::In.ReadToEnd(); $arn = aws dms describe-replication-tasks --filters Name=replication-task-id,Values=${var.project_name}-cdc-task --query 'ReplicationTasks[0].ReplicationTaskArn' --output text --region ${var.aws_region}; if (-not $arn -or $arn -eq 'None') { $arn = 'pending' }; (@{arn=$arn} | ConvertTo-Json -Compress)"
  ]
}

# --- S3: upload sample source data and CDC batch files ---

resource "aws_s3_object" "cdc_order_prefixes" {
  for_each = toset([
    "cdc/orders/source/",
    "cdc/orders/changes/",
  ])

  bucket  = local.bucket_name
  key     = each.value
  content = ""
}

resource "aws_s3_object" "source_orders" {
  bucket = local.bucket_name
  key    = "cdc/orders/source/source_orders.csv"
  source = "${path.module}/data/source_orders.csv"
  etag   = filemd5("${path.module}/data/source_orders.csv")

  depends_on = [aws_s3_object.cdc_order_prefixes]
}

resource "aws_s3_object" "cdc_insert_batch1" {
  bucket = local.bucket_name
  key    = "cdc/orders/changes/cdc_insert_batch1.csv"
  source = "${path.module}/data/cdc_insert_batch1.csv"
  etag   = filemd5("${path.module}/data/cdc_insert_batch1.csv")

  depends_on = [aws_s3_object.cdc_order_prefixes]
}

resource "aws_s3_object" "cdc_update_batch1" {
  bucket = local.bucket_name
  key    = "cdc/orders/changes/cdc_update_batch1.csv"
  source = "${path.module}/data/cdc_update_batch1.csv"
  etag   = filemd5("${path.module}/data/cdc_update_batch1.csv")

  depends_on = [aws_s3_object.cdc_order_prefixes]
}

resource "aws_s3_object" "cdc_delete_batch1" {
  bucket = local.bucket_name
  key    = "cdc/orders/changes/cdc_delete_batch1.csv"
  source = "${path.module}/data/cdc_delete_batch1.csv"
  etag   = filemd5("${path.module}/data/cdc_delete_batch1.csv")

  depends_on = [aws_s3_object.cdc_order_prefixes]
}

resource "aws_s3_object" "cdc_merge_script" {
  bucket = local.bucket_name
  key    = "scripts/cdc_merge.py"
  source = "${path.module}/scripts/cdc_merge.py"
  etag   = filemd5("${path.module}/scripts/cdc_merge.py")
}

# --- Glue job: OrderCDCMerge ---

resource "aws_cloudwatch_log_group" "glue_cdc_merge" {
  name              = "/aws-glue/jobs/OrderCDCMerge"
  retention_in_days = 7
}

resource "aws_glue_job" "order_cdc_merge" {
  name              = "OrderCDCMerge"
  role_arn          = module.iam.glue_service_role_arn
  glue_version      = "4.0"
  worker_type       = "G.1X"
  number_of_workers = 2

  command {
    name            = "glueetl"
    script_location = "s3://${local.bucket_name}/scripts/cdc_merge.py"
    python_version  = "3"
  }

  default_arguments = {
    "--job-language"                     = "python"
    "--job-bookmark-option"              = "job-bookmark-disable"
    "--enable-metrics"                   = "true"
    "--enable-continuous-cloudwatch-log" = "true"
    "--continuous-log-logGroup"          = aws_cloudwatch_log_group.glue_cdc_merge.name
    "--continuous-log-logStreamPrefix"   = "OrderCDCMerge"
    "--ACCOUNT_ID"                       = var.aws_account_id
  }

  tags = { Name = "OrderCDCMerge" }

  depends_on = [aws_s3_object.cdc_merge_script]
}
