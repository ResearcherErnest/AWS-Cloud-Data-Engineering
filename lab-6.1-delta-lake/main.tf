locals {
  bucket_name      = "data-lake-prod-${var.aws_account_id}"
  delta_table_path = "s3://${local.bucket_name}/delta-tables/"
}

module "iam" {
  source       = "../modules/iam"
  project_name = var.project_name
}

module "vpc" {
  source             = "../modules/vpc"
  project_name       = var.project_name
  aws_region         = var.aws_region
  enable_nat_gateway = true

  public_subnets  = { "1a" = { cidr = "10.0.1.0/24", az = "us-east-1a" } }
  private_subnets = {
    "1a" = { cidr = "10.0.2.0/24", az = "us-east-1a" }
    "1b" = { cidr = "10.0.3.0/24", az = "us-east-1b" }
  }
}

# --- IAM roles for EMR ---

resource "aws_iam_role" "emr_service" {
  name = "${var.project_name}-emr-service-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "elasticmapreduce.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "emr_service" {
  role       = aws_iam_role.emr_service.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonElasticMapReduceRole"
}

resource "aws_iam_role" "emr_ec2" {
  name = "${var.project_name}-emr-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "emr_ec2" {
  role       = aws_iam_role.emr_ec2.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonElasticMapReduceforEC2Role"
}

resource "aws_iam_instance_profile" "emr_ec2" {
  name = "${var.project_name}-emr-ec2-profile"
  role = aws_iam_role.emr_ec2.name
}

# --- Security group for EMR master/core nodes ---

resource "aws_security_group" "emr_master" {
  name   = "${var.project_name}-emr-master-sg"
  vpc_id = module.vpc.vpc_id

  ingress {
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

resource "aws_security_group" "emr_core" {
  name   = "${var.project_name}-emr-core-sg"
  vpc_id = module.vpc.vpc_id

  ingress {
    from_port       = 0
    to_port         = 0
    protocol        = "-1"
    security_groups = [aws_security_group.emr_master.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# --- Upload Delta Lake PySpark script ---

resource "aws_s3_object" "delta_script" {
  bucket                 = local.bucket_name
  key                    = "emr-scripts/delta_lake_demo.py"
  source                 = "${path.module}/scripts/delta_lake_demo.py"
  server_side_encryption = "AES256"
  etag                   = filemd5("${path.module}/scripts/delta_lake_demo.py")
}

# --- EMR cluster with Delta Lake ---

resource "aws_emr_cluster" "delta_lake" {
  name          = "${var.project_name}-delta-lake"
  release_label = "emr-6.15.0"

  applications = ["Spark"]

  ec2_attributes {
    subnet_id                         = module.vpc.private_subnet_id_list[0]
    emr_managed_master_security_group = aws_security_group.emr_master.id
    emr_managed_slave_security_group  = aws_security_group.emr_core.id
    instance_profile                  = aws_iam_instance_profile.emr_ec2.arn
    key_name                          = var.emr_key_pair != "" ? var.emr_key_pair : null
  }

  master_instance_group {
    instance_type = "m5.xlarge"
  }

  core_instance_group {
    instance_count = 1
    instance_type  = "m5.xlarge"

    ebs_config {
      size                 = 32
      type                 = "gp2"
      volumes_per_instance = 1
    }
  }

  configurations_json = jsonencode([
    {
      Classification = "spark-defaults"
      Properties = {
        "spark.jars.packages"                   = "io.delta:delta-core_2.12:2.4.0"
        "spark.sql.extensions"                  = "io.delta.sql.DeltaSparkSessionExtension"
        "spark.sql.catalog.spark_catalog"       = "org.apache.spark.sql.delta.catalog.DeltaCatalog"
        "spark.delta.logStore.class"            = "org.apache.spark.sql.delta.storage.S3SingleDriverLogStore"
      }
    }
  ])

  log_uri      = "s3://${local.bucket_name}/emr-logs/"
  service_role = aws_iam_role.emr_service.arn

  auto_termination_policy {
    idle_timeout = 3600
  }

  step {
    action_on_failure = "CONTINUE"
    name              = "RunDeltaLakeDemo"

    hadoop_jar_step {
      jar  = "command-runner.jar"
      args = [
        "spark-submit",
        "--packages", "io.delta:delta-core_2.12:2.4.0",
        "s3://${local.bucket_name}/emr-scripts/delta_lake_demo.py",
        "--delta_path", local.delta_table_path,
      ]
    }
  }

  tags = { Name = "${var.project_name}-delta-lake-cluster" }
}
