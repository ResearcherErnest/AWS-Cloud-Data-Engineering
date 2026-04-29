module "vpc" {
  source       = "../modules/vpc"
  project_name = var.project_name
  aws_region   = var.aws_region

  # MWAA requires NAT Gateway so workers can pull PyPI packages
  enable_nat_gateway = true

  public_subnets  = { "1a" = { cidr = "10.0.1.0/24", az = "us-east-1a" } }
  private_subnets = {
    "1a" = { cidr = "10.0.2.0/24", az = "us-east-1a" }
    "1b" = { cidr = "10.0.3.0/24", az = "us-east-1b" }
  }
}

# --- S3 bucket for MWAA (DAGs, plugins, requirements) ---

resource "aws_s3_bucket" "mwaa" {
  bucket        = "${var.project_name}-mwaa-${var.aws_account_id}"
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

# --- Upload DAG files ---

resource "aws_s3_object" "dags" {
  for_each = fileset("${path.module}/dags", "*.py")

  bucket                 = aws_s3_bucket.mwaa.id
  key                    = "dags/${each.value}"
  source                 = "${path.module}/dags/${each.value}"
  server_side_encryption = "AES256"
  etag                   = filemd5("${path.module}/dags/${each.value}")
}

# --- IAM role for MWAA ---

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

# --- Security group for MWAA ---

resource "aws_security_group" "mwaa" {
  name   = "${var.project_name}-mwaa-sg"
  vpc_id = module.vpc.vpc_id

  ingress {
    description = "MWAA self-reference"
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

# --- MWAA Environment ---

resource "aws_mwaa_environment" "airflow" {
  name               = "${var.project_name}-airflow"
  airflow_version    = "2.9.2"
  environment_class  = "mw1.small"
  execution_role_arn = aws_iam_role.mwaa.arn

  source_bucket_arn    = aws_s3_bucket.mwaa.arn
  dag_s3_path          = "dags/"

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

  depends_on = [aws_s3_object.dags]
}
