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

resource "aws_iam_role_policy_attachment" "datasync_s3" {
  role       = aws_iam_role.datasync_s3.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3FullAccess"
}

# --- Test EC2 server (simulates on-prem source) ---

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
  instance_type          = "t2.micro"
  subnet_id              = module.vpc.private_subnet_id_list[0]
  vpc_security_group_ids = [module.security_groups.private_compute_sg_id]
  iam_instance_profile   = aws_iam_instance_profile.datasync_agent.name

  key_name = var.ec2_key_pair_name != "" ? var.ec2_key_pair_name : null

  user_data = <<-EOF
    #!/bin/bash
    yum update -y
    # Create sample data directory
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
  role = module.iam.data_engineer_role_arn != "" ? split("/", module.iam.data_engineer_role_arn)[1] : "aws-progressive-labs-data-engineer-role"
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

resource "aws_sns_topic" "datasync_notifications" {
  name = "${var.project_name}-datasync-alerts"
}

resource "aws_cloudwatch_metric_alarm" "datasync_failure" {
  alarm_name          = "${var.project_name}-datasync-task-failure"
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = 1
  metric_name         = "TasksFailed"
  namespace           = "AWS/DataSync"
  period              = 300
  statistic           = "Sum"
  threshold           = 1
  alarm_description   = "DataSync task failed"
  alarm_actions       = [aws_sns_topic.datasync_notifications.arn]

  dimensions = {
    TaskId = aws_datasync_task.raw_to_processed.id
  }
}
