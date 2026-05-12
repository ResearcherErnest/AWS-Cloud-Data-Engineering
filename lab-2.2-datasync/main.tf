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

# --- IAM role for DataSync to access S3 ---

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

# Least-privilege inline policy scoped only to the data lake bucket.
# Replaced AmazonS3FullAccess (which granted access to ALL buckets in the account).
resource "aws_iam_role_policy" "datasync_s3_scoped" {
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
      ]
      Resource = [
        "arn:aws:s3:::${local.bucket_name}",
        "arn:aws:s3:::${local.bucket_name}/*",
      ]
    }]
  })
}

# IAM policies take up to ~30s to propagate globally across AWS.
# DataSync fires a live s3:PutObject bucket-access test immediately on task creation.
# Without this wait, the task creation fails with "Access denied" even though the
# policy is correctly attached — it simply hasn't propagated yet.
resource "time_sleep" "iam_propagation" {
  depends_on      = [aws_iam_role_policy.datasync_s3_scoped]
  create_duration = "30s"
}

# --- Test EC2 server (narrative only — simulates an on-prem file server) ---
# NOTE: This instance is NARRATIVE / DECORATIVE for the lab story.
# DataSync is configured S3→S3 (raw/ → processed/) and does NOT read from this instance.
# The actual source data is the CSV files in data/ uploaded to S3 raw/ by Terraform.
# The EC2 exists to represent the concept of an on-prem server in the architecture diagram.
# Remove this block (and the instance profile below) if you want to eliminate the ~$0.01/hr cost.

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
  instance_type          = "t3.micro"  # t2.micro not free-tier eligible in this account
  subnet_id              = module.vpc.private_subnet_id_list[1]  # us-east-1b (PDF Step 1.2)
  vpc_security_group_ids = [module.security_groups.private_compute_sg_id]
  iam_instance_profile   = aws_iam_instance_profile.datasync_agent.name

  key_name = var.ec2_key_pair_name != "" ? var.ec2_key_pair_name : null

  user_data = <<-EOF
    #!/bin/bash
    yum update -y
    # Create sample data directory (mirrors the lab story of an on-prem data source)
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

# --- Sample data files uploaded to S3 raw/ (initial batch for DataSync) ---
# These simulate the "on-premises" source files that DataSync will transfer.
# After the first sync run, upload data/new_customers.csv manually to test
# incremental sync (Part 7 of the PDF lab).

resource "aws_s3_object" "customer_master" {
  bucket                 = local.bucket_name
  key                    = "raw/customer_master.csv"
  source                 = "${local.data_dir}/customer_master.csv"
  etag                   = filemd5("${local.data_dir}/customer_master.csv")
  server_side_encryption = "AES256"  # required by bucket policy (deny unencrypted uploads)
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

# --- S3 Object Ownership: DataSync sends bucket-owner-full-control canned ACL on every
# write. BucketOwnerEnforced disables ACLs entirely, so that header causes "Access denied".
# BucketOwnerPreferred keeps ACLs enabled while still giving the bucket owner full control
# of any object uploaded with the bucket-owner-full-control canned ACL.

resource "aws_s3_bucket_ownership_controls" "data_lake" {
  bucket = local.bucket_name

  rule {
    object_ownership = "BucketOwnerPreferred"
  }
}

# --- Bucket policy: grant DataSync role access and fix the encryption deny condition.
# The bucket was created by a prior lab whose policy uses StringNotEquals on
# s3:x-amz-server-side-encryption. DataSync omits that header (relying on
# bucket-default AES256), so StringNotEquals evaluates true → Deny fires.
# StringNotEqualsIfExists skips the condition when the header is absent.

resource "aws_s3_bucket_policy" "datasync_access" {
  bucket = local.bucket_name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "DenyHTTP"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = ["arn:aws:s3:::${local.bucket_name}", "arn:aws:s3:::${local.bucket_name}/*"]
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      },
      {
        Sid       = "DenyUnencryptedUploads"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:PutObject"
        Resource  = "arn:aws:s3:::${local.bucket_name}/*"
        Condition = {
          StringNotEqualsIfExists = {
            "s3:x-amz-server-side-encryption" = ["aws:kms", "AES256"]
          }
        }
      },
      {
        Sid    = "AllowDataSyncRole"
        Effect = "Allow"
        Principal = {
          AWS = aws_iam_role.datasync_s3.arn
        }
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket",
          "s3:GetBucketLocation",
        ]
        Resource = ["arn:aws:s3:::${local.bucket_name}", "arn:aws:s3:::${local.bucket_name}/*"]
      },
    ]
  })
}

# --- DataSync S3 locations ---

resource "aws_datasync_location_s3" "source" {
  s3_bucket_arn = "arn:aws:s3:::${local.bucket_name}"
  subdirectory  = "/raw"

  s3_config {
    bucket_access_role_arn = aws_iam_role.datasync_s3.arn
  }
}

resource "aws_datasync_location_s3" "destination" {
  s3_bucket_arn = "arn:aws:s3:::${local.bucket_name}"
  subdirectory  = "/processed"

  s3_config {
    bucket_access_role_arn = aws_iam_role.datasync_s3.arn
  }
}

# --- DataSync task ---

resource "aws_datasync_task" "raw_to_processed" {
  name                     = "${var.project_name}-raw-to-processed"
  source_location_arn      = aws_datasync_location_s3.source.arn
  destination_location_arn = aws_datasync_location_s3.destination.arn

  depends_on = [
    aws_s3_bucket_ownership_controls.data_lake,
    aws_s3_bucket_policy.datasync_access,
    aws_cloudwatch_log_resource_policy.datasync,
    time_sleep.iam_propagation,  # wait for IAM policy to propagate before DataSync access test
  ]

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

  cloudwatch_log_group_arn = aws_cloudwatch_log_group.datasync.arn
}

# --- Monitoring ---

resource "aws_cloudwatch_log_group" "datasync" {
  name              = "/aws/datasync/${var.project_name}"
  retention_in_days = 7
}

# DataSync requires a resource policy on the log group before a task with
# log_level != NONE can be created. Without it, task creation fails.
resource "aws_cloudwatch_log_resource_policy" "datasync" {
  policy_name = "${var.project_name}-datasync-logs-policy"

  policy_document = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DataSyncLogsToCloudWatch"
      Effect    = "Allow"
      Principal = { Service = "datasync.amazonaws.com" }
      Action    = ["logs:PutLogEvents", "logs:CreateLogStream"]
      Resource  = "${aws_cloudwatch_log_group.datasync.arn}:*"
    }]
  })
}

resource "aws_sns_topic" "datasync_notifications" {
  name = "${var.project_name}-datasync-alerts"
}

resource "aws_cloudwatch_metric_alarm" "datasync_failure" {
  alarm_name          = "${var.project_name}-datasync-task-failure"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "TaskExecutionsFailed"  # Correct AWS DataSync metric name
  namespace           = "AWS/DataSync"
  period              = 300
  statistic           = "Sum"
  threshold           = 1
  alarm_description   = "DataSync task failed"
  alarm_actions       = [aws_sns_topic.datasync_notifications.arn]

  # The AWS/DataSync namespace uses the short task ID (task-xxxx), not the full ARN.
  # aws_datasync_task.id returns the full ARN, so we extract the task-xxxx suffix.
  # Without this, the alarm stays in INSUFFICIENT_DATA permanently.
  dimensions = {
    TaskId = split("/", aws_datasync_task.raw_to_processed.id)[1]
  }
}

# --- Optional SNS email subscription (Part 8 of PDF lab) ---
# Set sns_email in terraform.tfvars to auto-subscribe during apply.
# AWS will send a confirmation email — you must click the link to activate.

resource "aws_sns_topic_subscription" "email_alert" {
  count     = var.sns_email != "" ? 1 : 0
  topic_arn = aws_sns_topic.datasync_notifications.arn
  protocol  = "email"
  endpoint  = var.sns_email
}
