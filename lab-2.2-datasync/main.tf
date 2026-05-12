locals {
  bucket_name = "data-lake-prod-${var.aws_account_id}"
  data_dir    = "${path.module}/data"
}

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

# ---------------------------------------------------------------------------
# IAM: role that DataSync assumes to read/write the data-lake bucket
# ---------------------------------------------------------------------------

resource "aws_iam_role" "datasync_s3" {
  name = "${var.project_name}-datasync-s3-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "datasync.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# Scoped inline policy — only the actions DataSync actually needs on this bucket.
resource "aws_iam_role_policy" "datasync_s3" {
  name = "${var.project_name}-datasync-s3-policy"
  role = aws_iam_role.datasync_s3.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "s3:GetObject",
        "s3:PutObject",
        "s3:DeleteObject",
        "s3:ListBucket",
        "s3:GetBucketLocation",
        "s3:ListBucketMultipartUploads",
        "s3:AbortMultipartUpload",
        "s3:GetObjectTagging",
        "s3:PutObjectTagging",
      ]
      Resource = [
        "arn:aws:s3:::${local.bucket_name}",
        "arn:aws:s3:::${local.bucket_name}/*",
      ]
    }]
  })
}

# DataSync runs a live s3:PutObject access-test the moment the task is created.
# IAM policy changes can take up to ~15 s to propagate; this sleep ensures the
# policy is active before DataSync performs that test.
resource "time_sleep" "iam_propagation" {
  depends_on      = [aws_iam_role_policy.datasync_s3]
  create_duration = "20s"
}

# ---------------------------------------------------------------------------
# EC2: narrative "on-premises" file server (lab story only)
# DataSync is S3→S3 (raw/→processed/); this instance is not part of the sync path.
# ---------------------------------------------------------------------------

data "aws_ami" "amazon_linux_2" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["amzn2-ami-hvm-*-x86_64-gp2"]
  }
}

resource "aws_instance" "datasync_test_server" {
  ami                    = data.aws_ami.amazon_linux_2.id
  instance_type          = "t3.micro"
  subnet_id              = module.vpc.private_subnet_id_list[1]
  vpc_security_group_ids = [module.security_groups.private_compute_sg_id]
  iam_instance_profile   = aws_iam_instance_profile.datasync_agent.name

  key_name = var.ec2_key_pair_name != "" ? var.ec2_key_pair_name : null

  user_data = <<-EOF
    #!/bin/bash
    yum update -y
    mkdir -p /data/source
    for i in $(seq 1 10); do
      echo "record_id,value,timestamp" > /data/source/batch_$i.csv
      echo "$i,$(shuf -i 100-999 -n 1),$(date -Iseconds)" >> /data/source/batch_$i.csv
    done
  EOF

  tags = { Name = "${var.project_name}-datasync-test-server" }
}

resource "aws_iam_instance_profile" "datasync_agent" {
  name = "${var.project_name}-datasync-agent-profile"
  role = aws_iam_role.datasync_s3.name
}

# ---------------------------------------------------------------------------
# S3: seed data files (simulate on-prem batch from the lab PDF)
# ---------------------------------------------------------------------------

resource "aws_s3_object" "customer_master" {
  bucket                 = local.bucket_name
  key                    = "raw/customer_master.csv"
  source                 = "${local.data_dir}/customer_master.csv"
  etag                   = filemd5("${local.data_dir}/customer_master.csv")
  server_side_encryption = "AES256"
}

resource "aws_s3_object" "sales_history" {
  bucket                 = local.bucket_name
  key                    = "raw/sales_history.csv"
  source                 = "${local.data_dir}/sales_history.csv"
  etag                   = filemd5("${local.data_dir}/sales_history.csv")
  server_side_encryption = "AES256"
}

resource "aws_s3_object" "transaction_log" {
  bucket                 = local.bucket_name
  key                    = "raw/transaction_log.csv"
  source                 = "${local.data_dir}/transaction_log.csv"
  etag                   = filemd5("${local.data_dir}/transaction_log.csv")
  server_side_encryption = "AES256"
}

# ---------------------------------------------------------------------------
# S3: Object Ownership
# Buckets created after April 2023 default to BucketOwnerEnforced (ACLs off).
# DataSync attaches the bucket-owner-full-control canned ACL to every object it
# writes; that header is rejected when ACLs are disabled → "Access denied".
# BucketOwnerPreferred re-enables ACLs while preserving bucket-owner semantics.
# ---------------------------------------------------------------------------

resource "aws_s3_bucket_ownership_controls" "data_lake" {
  bucket = local.bucket_name

  rule {
    object_ownership = "BucketOwnerPreferred"
  }
}

# ---------------------------------------------------------------------------
# S3: bucket policy
# Explicit Allow for the DataSync role only — no Deny statements.
# Bucket-policy Deny conditions (DenyHTTP, DenyUnencryptedUploads) interfere
# with DataSync's internal access test and must not be present here.
# ---------------------------------------------------------------------------

resource "aws_s3_bucket_policy" "datasync_access" {
  bucket     = local.bucket_name
  depends_on = [aws_s3_bucket_ownership_controls.data_lake]

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowDataSync"
      Effect    = "Allow"
      Principal = { AWS = aws_iam_role.datasync_s3.arn }
      Action = [
        "s3:GetObject",
        "s3:PutObject",
        "s3:DeleteObject",
        "s3:ListBucket",
        "s3:GetBucketLocation",
      ]
      Resource = [
        "arn:aws:s3:::${local.bucket_name}",
        "arn:aws:s3:::${local.bucket_name}/*",
      ]
    }]
  })
}

# ---------------------------------------------------------------------------
# DataSync locations
# ---------------------------------------------------------------------------

resource "aws_datasync_location_s3" "source" {
  s3_bucket_arn = "arn:aws:s3:::${local.bucket_name}"
  subdirectory  = "/raw"

  s3_config {
    bucket_access_role_arn = aws_iam_role.datasync_s3.arn
  }

  depends_on = [
    aws_s3_bucket_policy.datasync_access,
    time_sleep.iam_propagation,
  ]
}

resource "aws_datasync_location_s3" "destination" {
  s3_bucket_arn = "arn:aws:s3:::${local.bucket_name}"
  subdirectory  = "/processed"

  s3_config {
    bucket_access_role_arn = aws_iam_role.datasync_s3.arn
  }

  depends_on = [
    aws_s3_bucket_policy.datasync_access,
    time_sleep.iam_propagation,
  ]
}

# ---------------------------------------------------------------------------
# CloudWatch: log group + resource policy
# DataSync requires a resource policy on the log group before a task with
# log_level != OFF can be created successfully.
# ---------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "datasync" {
  name              = "/aws/datasync/${var.project_name}"
  retention_in_days = 7
}

resource "aws_cloudwatch_log_resource_policy" "datasync" {
  policy_name = "${var.project_name}-datasync-logs"

  policy_document = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DataSyncLogs"
      Effect    = "Allow"
      Principal = { Service = "datasync.amazonaws.com" }
      Action    = ["logs:PutLogEvents", "logs:CreateLogStream"]
      Resource  = "${aws_cloudwatch_log_group.datasync.arn}:*"
    }]
  })
}

# ---------------------------------------------------------------------------
# DataSync task: raw/ → processed/, daily at 03:00 UTC
# ---------------------------------------------------------------------------

resource "aws_datasync_task" "raw_to_processed" {
  name                     = "${var.project_name}-raw-to-processed"
  source_location_arn      = aws_datasync_location_s3.source.arn
  destination_location_arn = aws_datasync_location_s3.destination.arn
  cloudwatch_log_group_arn = aws_cloudwatch_log_group.datasync.arn

  options {
    bytes_per_second       = -1
    verify_mode            = "ONLY_FILES_TRANSFERRED"
    overwrite_mode         = "ALWAYS"
    atime                  = "BEST_EFFORT"
    mtime                  = "PRESERVE"
    uid                    = "NONE"
    gid                    = "NONE"
    preserve_deleted_files = "REMOVE"
    posix_permissions      = "NONE"
    task_queueing          = "ENABLED"
    log_level              = "BASIC"
  }

  schedule {
    schedule_expression = "cron(0 3 * * ? *)"
  }

  depends_on = [
    aws_cloudwatch_log_resource_policy.datasync,
    time_sleep.iam_propagation,
  ]
}

# ---------------------------------------------------------------------------
# Monitoring: SNS topic + CloudWatch alarm for task failures
# ---------------------------------------------------------------------------

resource "aws_sns_topic" "datasync_notifications" {
  name = "${var.project_name}-datasync-alerts"
}

resource "aws_cloudwatch_metric_alarm" "datasync_failure" {
  alarm_name          = "${var.project_name}-datasync-task-failure"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "TaskExecutionsFailed"
  namespace           = "AWS/DataSync"
  period              = 3600
  statistic           = "Sum"
  threshold           = 1
  alarm_description   = "DataSync task failed"
  alarm_actions       = [aws_sns_topic.datasync_notifications.arn]

  dimensions = {
    TaskId = split("/", aws_datasync_task.raw_to_processed.id)[1]
  }
}

resource "aws_sns_topic_subscription" "email_alert" {
  count     = var.sns_email != "" ? 1 : 0
  topic_arn = aws_sns_topic.datasync_notifications.arn
  protocol  = "email"
  endpoint  = var.sns_email
}
