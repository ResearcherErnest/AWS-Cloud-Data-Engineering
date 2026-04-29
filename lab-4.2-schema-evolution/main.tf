locals {
  bucket_name = "data-lake-prod-${var.aws_account_id}"
  script_key  = "glue-scripts/schema_evolution_job.py"
}

module "iam" {
  source       = "../modules/iam"
  project_name = var.project_name
}

# --- Glue Schema Registry ---

resource "aws_glue_registry" "lab" {
  registry_name = "${var.project_name}-registry"
  description   = "Schema registry for lab 4.2 schema evolution"
}

# --- Schema v1 (initial) ---

resource "aws_glue_schema" "customer_events" {
  schema_name       = "customer-events"
  registry_arn      = aws_glue_registry.lab.arn
  data_format       = "AVRO"
  compatibility     = "BACKWARD"
  description       = "Customer event schema with backward-compatible evolution"

  schema_definition = jsonencode({
    type      = "record"
    name      = "CustomerEvent"
    namespace = "com.awslabs"
    fields = [
      { name = "event_id",   type = "string" },
      { name = "user_id",    type = "string" },
      { name = "event_type", type = "string" },
      { name = "timestamp",  type = "long" },
    ]
  })
}

# --- Upload schema evolution ETL script ---

resource "aws_s3_object" "evolution_script" {
  bucket = local.bucket_name
  key    = local.script_key
  source = "${path.module}/scripts/schema_evolution_job.py"
  etag   = filemd5("${path.module}/scripts/schema_evolution_job.py")

  server_side_encryption = "AES256"
}

# --- Glue ETL job with schema evolution enabled ---

resource "aws_glue_job" "schema_evolution_job" {
  name              = "${var.project_name}-schema-evolution"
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
    "--enable-metrics"                   = "true"
    "--enable-continuous-cloudwatch-log" = "true"
    "--TempDir"                          = "s3://${local.bucket_name}/temp/"
    "--SOURCE_PATH"                      = "s3://${local.bucket_name}/raw/"
    "--TARGET_PATH"                      = "s3://${local.bucket_name}/processed/schema-evolution/"
    "--REGISTRY_NAME"                    = aws_glue_registry.lab.registry_name
    "--SCHEMA_NAME"                      = aws_glue_schema.customer_events.schema_name
    # Enable schema evolution in Glue DynamicFrame
    "--enable-glue-datacatalog"          = "true"
  }

  depends_on = [aws_s3_object.evolution_script]
}
