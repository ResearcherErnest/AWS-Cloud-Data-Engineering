locals {
  bucket_name  = "data-lake-prod-${var.aws_account_id}"
  script_key   = "glue-scripts/etl_job.py"
}

module "iam" {
  source       = "../modules/iam"
  project_name = var.project_name
}

# --- Upload PySpark script to S3 ---

resource "aws_s3_object" "etl_script" {
  bucket = local.bucket_name
  key    = local.script_key
  source = "${path.module}/scripts/etl_job.py"
  etag   = filemd5("${path.module}/scripts/etl_job.py")

  server_side_encryption = "AES256"
}

# --- CloudWatch log group for job logs ---

resource "aws_cloudwatch_log_group" "glue_etl" {
  name              = "/aws-glue/jobs/${var.project_name}-etl"
  retention_in_days = 7
}

# --- Glue ETL job ---

resource "aws_glue_job" "etl_job" {
  name              = "${var.project_name}-pyspark-etl"
  role_arn          = module.iam.glue_service_role_arn
  glue_version      = "4.0"
  worker_type       = "G.1X"
  number_of_workers = 2
  timeout           = 10

  command {
    name            = "glueetl"
    script_location = "s3://${local.bucket_name}/${local.script_key}"
    python_version  = "3"
  }

  default_arguments = {
    "--job-language"                     = "python"
    "--job-bookmark-option"              = "job-bookmark-enable"
    "--enable-metrics"                   = "true"
    "--enable-continuous-cloudwatch-log" = "true"
    "--continuous-log-logGroup"          = aws_cloudwatch_log_group.glue_etl.name
    "--TempDir"                          = "s3://${local.bucket_name}/temp/"
    "--SOURCE_PATH"                      = "s3://${local.bucket_name}/raw/"
    "--TARGET_PATH"                      = "s3://${local.bucket_name}/processed/"
    "--DATABASE_NAME"                    = "${var.project_name}_processed"
  }

  depends_on = [aws_s3_object.etl_script]
}
