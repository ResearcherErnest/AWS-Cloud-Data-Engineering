# Resolve the AWS account ID automatically — no need to hardcode it
data "aws_caller_identity" "current" {}

locals {
  account_id    = data.aws_caller_identity.current.account_id
  datalake_name = "data-lake-prod-${local.account_id}"
}

# ---------------------------------------------------------------------------
# VPC (NAT Gateway required so MWAA workers can reach PyPI + AWS APIs)
# ---------------------------------------------------------------------------

module "vpc" {
  source       = "../modules/vpc"
  project_name = var.project_name
  aws_region   = var.aws_region

  enable_nat_gateway = true

  public_subnets = { "1a" = { cidr = "10.0.1.0/24", az = "us-east-1a" } }
  private_subnets = {
    "1a" = { cidr = "10.0.2.0/24", az = "us-east-1a" }
    "1b" = { cidr = "10.0.3.0/24", az = "us-east-1b" }
  }
}

# ---------------------------------------------------------------------------
# Data lake S3 bucket (raw/ and processed/ zones targeted by the DAG)
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "datalake" {
  bucket        = local.datalake_name
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "datalake" {
  bucket                  = aws_s3_bucket.datalake.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Seed the raw zone with real sample data.
#
# This must be a VALID Parquet file, not an empty placeholder: a zero-byte
# object still satisfies the S3KeySensor, but spark.read.parquet() then fails
# on the footer read and the whole DAG dies at run_pyspark_etl. Regenerate with
# `python scripts/generate_seed_data.py`.
resource "aws_s3_object" "raw_seed" {
  bucket = aws_s3_bucket.datalake.id
  key    = "raw/sample_orders.parquet"
  source = "${path.module}/seed-data/sample_orders.parquet"
  etag   = filemd5("${path.module}/seed-data/sample_orders.parquet")
}

# ---------------------------------------------------------------------------
# S3 bucket for MWAA (DAGs, plugins, requirements, ETL scripts)
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "mwaa" {
  bucket        = "${var.project_name}-mwaa-${local.account_id}"
  force_destroy = true
}

resource "aws_s3_bucket_versioning" "mwaa" {
  bucket = aws_s3_bucket.mwaa.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_public_access_block" "mwaa" {
  bucket                  = aws_s3_bucket.mwaa.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Every object below declares depends_on the versioning resource. Without it
# Terraform creates the objects and the versioning config in parallel, and if an
# object wins the race it lands unversioned — `version_id` comes back null,
# which makes requirements_s3_object_version invalid and fails MWAA creation
# roughly 25 minutes into the apply.

# Upload DAG files
resource "aws_s3_object" "dags" {
  for_each = fileset("${path.module}/dags", "*.py")

  bucket                 = aws_s3_bucket.mwaa.id
  key                    = "dags/${each.value}"
  source                 = "${path.module}/dags/${each.value}"
  server_side_encryption = "AES256"
  etag                   = filemd5("${path.module}/dags/${each.value}")

  depends_on = [aws_s3_bucket_versioning.mwaa]
}

# Upload requirements.txt (pins amazon provider version for MWAA)
resource "aws_s3_object" "requirements" {
  bucket = aws_s3_bucket.mwaa.id
  key    = "requirements.txt"
  source = "${path.module}/requirements.txt"
  etag   = filemd5("${path.module}/requirements.txt")

  depends_on = [aws_s3_bucket_versioning.mwaa]
}

# Upload PySpark ETL script used by the Glue job
resource "aws_s3_object" "etl_script" {
  bucket = aws_s3_bucket.mwaa.id
  key    = "scripts/pyspark_etl.py"
  source = "${path.module}/scripts/pyspark_etl.py"
  etag   = filemd5("${path.module}/scripts/pyspark_etl.py")

  depends_on = [aws_s3_bucket_versioning.mwaa]
}

# ---------------------------------------------------------------------------
# IAM — MWAA execution role
# ---------------------------------------------------------------------------

resource "aws_iam_role" "mwaa" {
  name = "${var.project_name}-mwaa-execution-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Service = ["airflow.amazonaws.com", "airflow-env.amazonaws.com"] }
        Action    = "sts:AssumeRole"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "mwaa_policies" {
  for_each = toset([
    "arn:aws:iam::aws:policy/AmazonS3FullAccess",
    "arn:aws:iam::aws:policy/AWSGlueConsoleFullAccess",
    "arn:aws:iam::aws:policy/AWSStepFunctionsFullAccess",
    "arn:aws:iam::aws:policy/CloudWatchFullAccess",
  ])

  role       = aws_iam_role.mwaa.name
  policy_arn = each.value
}

# MWAA requires specific permissions not covered by the managed policies above:
# - airflow:PublishMetrics for environment health metrics
# - SQS permissions for the Celery executor internal queues
# - Scoped CloudWatch Logs for the airflow-<env>-* log groups
# - KMS via-service for SQS/S3 envelope encryption
resource "aws_iam_role_policy" "mwaa_execution" {
  name = "${var.project_name}-mwaa-execution-policy"
  role = aws_iam_role.mwaa.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "AllowPublishMetrics"
        Effect   = "Allow"
        Action   = "airflow:PublishMetrics"
        Resource = "arn:aws:airflow:${var.aws_region}:${local.account_id}:environment/${var.project_name}-airflow"
      },
      {
        Sid    = "AllowAirflowLogs"
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:GetLogEvents",
          "logs:GetLogRecord",
          "logs:GetLogDelivery",
          "logs:ListLogDeliveries",
          "logs:DeleteLogDelivery",
          "logs:CreateLogDelivery",
          "logs:PutRetentionPolicy",
          "logs:PutDestination",
          "logs:DescribeLogGroups"
        ]
        Resource = "arn:aws:logs:${var.aws_region}:${local.account_id}:log-group:airflow-${var.project_name}-airflow-*"
      },
      {
        Sid      = "AllowPutMetricData"
        Effect   = "Allow"
        Action   = "cloudwatch:PutMetricData"
        Resource = "*"
      },
      {
        Sid    = "AllowCelerySQS"
        Effect = "Allow"
        Action = [
          "sqs:ChangeMessageVisibility",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes",
          "sqs:GetQueueUrl",
          "sqs:ReceiveMessage",
          "sqs:SendMessage"
        ]
        Resource = "arn:aws:sqs:${var.aws_region}:*:airflow-celery-*"
      },
      {
        Sid    = "AllowKMSViaService"
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:DescribeKey",
          "kms:GenerateDataKey*",
          "kms:Encrypt"
        ]
        NotResource = "arn:aws:kms:*:${local.account_id}:key/*"
        Condition = {
          StringLike = {
            "kms:ViaService" = [
              "sqs.${var.aws_region}.amazonaws.com",
              "s3.${var.aws_region}.amazonaws.com"
            ]
          }
        }
      }
    ]
  })
}

# ---------------------------------------------------------------------------
# IAM — Glue service role (used by crawler and ETL job)
# ---------------------------------------------------------------------------

resource "aws_iam_role" "glue" {
  name = "${var.project_name}-glue-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Service = "glue.amazonaws.com" }
        Action    = "sts:AssumeRole"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "glue_service" {
  role       = aws_iam_role.glue.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}

resource "aws_iam_role_policy_attachment" "glue_s3" {
  role       = aws_iam_role.glue.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3FullAccess"
}

# ---------------------------------------------------------------------------
# Security group for MWAA
# ---------------------------------------------------------------------------

resource "aws_security_group" "mwaa" {
  name   = "${var.project_name}-mwaa-sg"
  vpc_id = module.vpc.vpc_id

  ingress {
    description = "MWAA self-reference (scheduler to workers)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# ---------------------------------------------------------------------------
# Glue Data Catalog database
# ---------------------------------------------------------------------------

resource "aws_glue_catalog_database" "raw" {
  name        = "${var.project_name}-raw-db"
  description = "Glue catalog database for raw zone"
}

# ---------------------------------------------------------------------------
# Glue Crawler — discovers schema in raw/ and updates the catalog
# ---------------------------------------------------------------------------

resource "aws_glue_crawler" "raw" {
  name          = "${var.project_name}-raw-crawler"
  role          = aws_iam_role.glue.arn
  database_name = aws_glue_catalog_database.raw.name
  description   = "Crawls s3://${local.datalake_name}/raw/ to update Glue catalog"

  s3_target {
    path = "s3://${aws_s3_bucket.datalake.id}/raw/"
  }

  schema_change_policy {
    delete_behavior = "LOG"
    update_behavior = "UPDATE_IN_DATABASE"
  }
}

# ---------------------------------------------------------------------------
# Glue ETL Job — PySpark transform: raw/ -> processed/
# ---------------------------------------------------------------------------

resource "aws_glue_job" "pyspark_etl" {
  name              = "${var.project_name}-pyspark-etl"
  role_arn          = aws_iam_role.glue.arn
  glue_version      = "4.0"
  worker_type       = "G.1X"
  number_of_workers = 2

  command {
    name            = "glueetl"
    script_location = "s3://${aws_s3_bucket.mwaa.id}/scripts/pyspark_etl.py"
    python_version  = "3"
  }

  default_arguments = {
    "--job-language"                     = "python"
    "--enable-continuous-cloudwatch-log" = "true"
    "--enable-metrics"                   = "true"
    "--TempDir"                          = "s3://${aws_s3_bucket.datalake.id}/tmp/glue/"
    "--SOURCE_PATH"                      = "s3://${aws_s3_bucket.datalake.id}/raw/"
    "--TARGET_PATH"                      = "s3://${aws_s3_bucket.datalake.id}/processed/"
  }

  depends_on = [aws_s3_object.etl_script]
}

# ---------------------------------------------------------------------------
# MWAA Environment
# ---------------------------------------------------------------------------

resource "aws_mwaa_environment" "airflow" {
  name               = "${var.project_name}-airflow"
  airflow_version    = "2.9.2"
  environment_class  = "mw1.small"
  execution_role_arn = aws_iam_role.mwaa.arn

  source_bucket_arn              = aws_s3_bucket.mwaa.arn
  dag_s3_path                    = "dags/"
  requirements_s3_path           = "requirements.txt"
  requirements_s3_object_version = aws_s3_object.requirements.version_id

  # Public access so you can reach the Airflow UI from a browser during the lab
  webserver_access_mode = "PUBLIC_ONLY"

  max_workers = 2

  airflow_configuration_options = {
    "core.load_default_connections" = "false"
    "core.load_examples"            = "false"
    "webserver.dag_default_view"    = "graph"
  }

  network_configuration {
    security_group_ids = [aws_security_group.mwaa.id]
    subnet_ids         = module.vpc.private_subnet_id_list
  }

  logging_configuration {
    dag_processing_logs {
      enabled   = true
      log_level = "INFO"
    }
    scheduler_logs {
      enabled   = true
      log_level = "INFO"
    }
    task_logs {
      enabled   = true
      log_level = "INFO"
    }
    webserver_logs {
      enabled   = true
      log_level = "INFO"
    }
    worker_logs {
      enabled   = true
      log_level = "INFO"
    }
  }

  depends_on = [
    aws_s3_object.dags,
    aws_s3_object.requirements,
    aws_iam_role_policy.mwaa_execution,
    aws_iam_role_policy_attachment.mwaa_policies,
  ]
}
