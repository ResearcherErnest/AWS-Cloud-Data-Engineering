locals {
  bucket_name = "data-lake-prod-${var.aws_account_id}"
  script_key  = "glue-scripts/customer_schema_validation.py"
  data_prefix = "schemas"

  schema_v2_def = jsonencode({
    type      = "record"
    name      = "Customer"
    namespace = "com.company.data"
    fields = [
      { name = "customer_id", type = "string", doc = "Unique customer identifier" },
      { name = "email",       type = "string", doc = "Customer email address" },
      { name = "signup_date", type = "string", doc = "Date customer signed up (ISO 8601 format)" },
      { name = "country",     type = "string", doc = "Customer country (ISO 3166-1 alpha-2 code)" },
      { name = "phone", type = ["null", "string"], default = null,
        doc = "Customer phone number (optional, added v2.0)" },
    ]
  })

  schema_v3_def = jsonencode({
    type      = "record"
    name      = "Customer"
    namespace = "com.company.data"
    fields = [
      { name = "customer_id", type = "string", doc = "Unique customer identifier" },
      { name = "email",       type = "string", doc = "Customer email address" },
      { name = "signup_date", type = "string", doc = "Date customer signed up (ISO 8601 format)" },
      { name = "country",     type = "string", doc = "Customer country (ISO 3166-1 alpha-2 code)" },
      { name = "phone", type = ["null", "string"], default = null,
        doc = "Customer phone number (optional, added v2.0)" },
      { name = "subscription_tier", type = ["null", "string"], default = null,
        doc = "Subscription level: free, pro, enterprise (optional, added v3.0)" },
    ]
  })
}

module "iam" {
  source       = "../modules/iam"
  project_name = var.project_name
}

# Reference the existing data-lake bucket created by prior labs
data "aws_s3_bucket" "data_lake" {
  bucket = local.bucket_name
}

# --- Glue Schema Registry ---

resource "aws_glue_registry" "lab" {
  registry_name = "${var.project_name}-registry"
  description   = "Schema registry for lab 4.2 schema evolution"
}

# --- CustomerSchema v1.0 (initial — 4 required fields) ---

resource "aws_glue_schema" "customer_schema" {
  schema_name   = "CustomerSchema"
  registry_arn  = aws_glue_registry.lab.arn
  data_format   = "AVRO"
  compatibility = "BACKWARD"
  description   = "Customer schema v1.0 backward-compatible evolution"

  schema_definition = jsonencode({
    type      = "record"
    name      = "Customer"
    namespace = "com.company.data"
    fields = [
      { name = "customer_id", type = "string", doc = "Unique customer identifier" },
      { name = "email",       type = "string", doc = "Customer email address" },
      { name = "signup_date", type = "string", doc = "Date customer signed up (ISO 8601 format)" },
      { name = "country",     type = "string", doc = "Customer country (ISO 3166-1 alpha-2 code)" },
    ]
  })
}

# --- CustomerSchema v2.0: adds optional phone field (BACKWARD compatible) ---

resource "null_resource" "schema_v2" {
  triggers = {
    schema_arn = aws_glue_schema.customer_schema.arn
    definition = sha256(local.schema_v2_def)
  }

  depends_on = [aws_glue_schema.customer_schema]

  provisioner "local-exec" {
    interpreter = ["PowerShell", "-Command"]
    command     = <<-EOT
      [System.IO.File]::WriteAllText('schema_v2_tmp.json', '${local.schema_v2_def}', [System.Text.UTF8Encoding]::new($false))
      aws glue register-schema-version --schema-id SchemaArn=${aws_glue_schema.customer_schema.arn} --schema-definition file://schema_v2_tmp.json --region ${var.aws_region}
      Remove-Item 'schema_v2_tmp.json' -ErrorAction SilentlyContinue
    EOT
  }
}

# --- CustomerSchema v3.0: adds optional subscription_tier field (BACKWARD compatible) ---

resource "null_resource" "schema_v3" {
  triggers = {
    schema_arn = aws_glue_schema.customer_schema.arn
    definition = sha256(local.schema_v3_def)
  }

  depends_on = [null_resource.schema_v2]

  provisioner "local-exec" {
    interpreter = ["PowerShell", "-Command"]
    command     = <<-EOT
      [System.IO.File]::WriteAllText('schema_v3_tmp.json', '${local.schema_v3_def}', [System.Text.UTF8Encoding]::new($false))
      aws glue register-schema-version --schema-id SchemaArn=${aws_glue_schema.customer_schema.arn} --schema-definition file://schema_v3_tmp.json --region ${var.aws_region}
      Remove-Item 'schema_v3_tmp.json' -ErrorAction SilentlyContinue
    EOT
  }
}

# --- Sample data uploads ---

resource "aws_s3_object" "data_v1" {
  bucket                 = data.aws_s3_bucket.data_lake.bucket
  key                    = "${local.data_prefix}/v1.0/customers_v1.json"
  source                 = "${path.module}/scripts/data/customers_v1.json"
  etag                   = filemd5("${path.module}/scripts/data/customers_v1.json")
  server_side_encryption = "AES256"
}

resource "aws_s3_object" "data_v2" {
  bucket                 = data.aws_s3_bucket.data_lake.bucket
  key                    = "${local.data_prefix}/v2.0/customers_v2.json"
  source                 = "${path.module}/scripts/data/customers_v2.json"
  etag                   = filemd5("${path.module}/scripts/data/customers_v2.json")
  server_side_encryption = "AES256"
}

resource "aws_s3_object" "data_v3" {
  bucket                 = data.aws_s3_bucket.data_lake.bucket
  key                    = "${local.data_prefix}/v3.0/customers_v3.json"
  source                 = "${path.module}/scripts/data/customers_v3.json"
  etag                   = filemd5("${path.module}/scripts/data/customers_v3.json")
  server_side_encryption = "AES256"
}

# --- Upload Glue validation script ---

resource "aws_s3_object" "validation_script" {
  bucket                 = data.aws_s3_bucket.data_lake.bucket
  key                    = local.script_key
  source                 = "${path.module}/scripts/customer_schema_validation.py"
  etag                   = filemd5("${path.module}/scripts/customer_schema_validation.py")
  server_side_encryption = "AES256"
}

# --- Glue ETL job: CustomerSchemaValidation ---

resource "aws_glue_job" "customer_schema_validation" {
  name              = "CustomerSchemaValidation"
  role_arn          = module.iam.glue_service_role_arn
  glue_version      = "4.0"
  worker_type       = "G.1X"
  number_of_workers = 2
  timeout           = 10

  command {
    name            = "glueetl"
    script_location = "s3://${data.aws_s3_bucket.data_lake.bucket}/${local.script_key}"
    python_version  = "3"
  }

  default_arguments = {
    "--job-language"                     = "python"
    "--enable-metrics"                   = "true"
    "--enable-continuous-cloudwatch-log" = "true"
    "--TempDir"                          = "s3://${data.aws_s3_bucket.data_lake.bucket}/temp/"
    "--BUCKET_NAME"                      = data.aws_s3_bucket.data_lake.bucket
    "--REGISTRY_NAME"                    = aws_glue_registry.lab.registry_name
    "--SCHEMA_NAME"                      = aws_glue_schema.customer_schema.schema_name
    "--enable-glue-datacatalog"          = "true"
  }

  depends_on = [aws_s3_object.validation_script]
}
