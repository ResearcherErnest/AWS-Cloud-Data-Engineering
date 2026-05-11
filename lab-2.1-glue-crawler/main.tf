locals {
  bucket_name = "data-lake-prod-${var.aws_account_id}"
}

# Reference the S3 bucket created in Lab 1.3
data "aws_s3_bucket" "data_lake" {
  bucket = local.bucket_name
}

# --- Test sample data ---

resource "aws_s3_object" "test_customers_csv" {
  bucket = data.aws_s3_bucket.data_lake.id
  key    = "raw/customers/test_customers.csv"
  source = "${path.module}/data/test_customers.csv"
  etag   = filemd5("${path.module}/data/test_customers.csv")

  content_type           = "text/csv"
  server_side_encryption = "AES256"
}

resource "aws_s3_object" "test_orders_csv" {
  bucket = data.aws_s3_bucket.data_lake.id
  key    = "raw/orders/test_orders.csv"
  source = "${path.module}/data/test_orders.csv"
  etag   = filemd5("${path.module}/data/test_orders.csv")

  content_type           = "text/csv"
  server_side_encryption = "AES256"
}

module "iam" {
  source       = "../modules/iam"
  project_name = var.project_name
}

# import {
#   to = module.iam.aws_iam_role.data_engineer
#   id = "${var.project_name}-data-engineer-role"
# }

# import {
#   to = module.iam.aws_iam_role.glue_service
#   id = "${var.project_name}-glue-service-role"
# }

# import {
#   to = module.iam.aws_iam_role.lambda_execution
#   id = "${var.project_name}-lambda-execution-role"
# }

# import {
#   to = module.iam.aws_iam_role.redshift
#   id = "${var.project_name}-redshift-role"
# }

# import {
#   to = module.iam.aws_iam_role.analyst_readonly
#   id = "${var.project_name}-analyst-readonly-role"
# }

# import {
#   to = module.iam.aws_iam_role.firehose_delivery
#   id = "${var.project_name}-firehose-delivery-role"
# }

# import {
#   to = module.iam.aws_iam_role.step_functions
#   id = "${var.project_name}-step-functions-role"
# }

# import {
#   to = module.iam.aws_iam_policy.datalake_bucket_access
#   id = "arn:aws:iam::${var.aws_account_id}:policy/${var.project_name}-datalake-bucket-access"
# }

# --- Glue Data Catalog databases ---

resource "aws_glue_catalog_database" "raw_data" {
  name        = "${var.project_name}_raw"
  description = "Catalog database for raw zone S3 data"
}

resource "aws_glue_catalog_database" "processed_data" {
  name        = "${var.project_name}_processed"
  description = "Catalog database for processed zone S3 data"
}

# --- Glue Catalog Tables ---

resource "aws_glue_catalog_table" "test_customers" {
  name          = "test_customers"
  database_name = aws_glue_catalog_database.raw_data.name
  description   = "Customer records — auto-seeded for crawler lab (6 columns)"
  table_type    = "EXTERNAL_TABLE"

  parameters = {
    "classification"          = "csv"
    "skip.header.line.count"  = "1"
    "delimiter"               = ","
  }

  storage_descriptor {
    location      = "s3://${local.bucket_name}/raw/customers/"
    input_format  = "org.apache.hadoop.mapred.TextInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat"
    compressed    = false

    ser_de_info {
      serialization_library = "org.apache.hadoop.hive.serde2.lazy.LazySimpleSerDe"
      parameters = {
        "field.delim"            = ","
        "skip.header.line.count" = "1"
      }
    }

    columns {
      name = "customer_id"
      type = "bigint"
    }
    columns {
      name = "name"
      type = "string"
    }
    columns {
      name = "email"
      type = "string"
    }
    columns {
      name = "country"
      type = "string"
    }
    columns {
      name = "created_date"
      type = "string"
    }
    columns {
      name = "purchase_amount"
      type = "double"
    }
  }

  depends_on = [aws_s3_object.test_customers_csv]
}

resource "aws_glue_catalog_table" "test_orders" {
  name          = "test_orders"
  database_name = aws_glue_catalog_database.raw_data.name
  description   = "Order records — auto-seeded for crawler lab (5 columns)"
  table_type    = "EXTERNAL_TABLE"

  parameters = {
    "classification"         = "csv"
    "skip.header.line.count" = "1"
    "delimiter"              = ","
  }

  storage_descriptor {
    location      = "s3://${local.bucket_name}/raw/orders/"
    input_format  = "org.apache.hadoop.mapred.TextInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat"
    compressed    = false

    ser_de_info {
      serialization_library = "org.apache.hadoop.hive.serde2.lazy.LazySimpleSerDe"
      parameters = {
        "field.delim"            = ","
        "skip.header.line.count" = "1"
      }
    }

    columns {
      name = "order_id"
      type = "bigint"
    }
    columns {
      name = "customer_id"
      type = "bigint"
    }
    columns {
      name = "order_date"
      type = "string"
    }
    columns {
      name = "total_amount"
      type = "double"
    }
    columns {
      name = "status"
      type = "string"
    }
  }

  depends_on = [aws_s3_object.test_orders_csv]
}

# --- Glue Crawlers ---

resource "aws_glue_crawler" "raw_crawler" {
  name          = "${var.project_name}-raw-crawler"
  database_name = aws_glue_catalog_database.raw_data.name
  role          = module.iam.glue_service_role_arn
  description   = "Crawls raw/ prefix and infers schema into the raw catalog"
  schedule      = "cron(0 2 * * ? *)"

  s3_target {
    path = "s3://${local.bucket_name}/raw/"
  }

  schema_change_policy {
    update_behavior = "UPDATE_IN_DATABASE"
    delete_behavior = "LOG"
  }

  configuration = jsonencode({
    Version = 1.0
    CrawlerOutput = {
      Partitions = { AddOrUpdateBehavior = "InheritFromTable" }
    }
  })
}

resource "aws_glue_crawler" "processed_crawler" {
  name          = "${var.project_name}-processed-crawler"
  database_name = aws_glue_catalog_database.processed_data.name
  role          = module.iam.glue_service_role_arn
  description   = "Crawls processed/ prefix for downstream Athena/Spectrum queries"
  schedule      = "cron(0 2 * * ? *)"

  s3_target {
    path = "s3://${local.bucket_name}/processed/"
  }

  schema_change_policy {
    update_behavior = "UPDATE_IN_DATABASE"
    delete_behavior = "LOG"
  }

  configuration = jsonencode({
    Version = 1.0
    CrawlerOutput = {
      Partitions = { AddOrUpdateBehavior = "InheritFromTable" }
    }
  })
}

# --- Athena workgroup ---

resource "aws_athena_workgroup" "lab" {
  name          = "${var.project_name}-lab-workgroup"
  description   = "Athena workgroup for lab queries"
  state         = "ENABLED"
  force_destroy = true

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true
    bytes_scanned_cutoff_per_query     = 1073741824 # 1 GB safety limit

    result_configuration {
      output_location = "s3://data-lake-prod-logs-${var.aws_account_id}/athena-results/"

      encryption_configuration {
        encryption_option = "SSE_S3"
      }
    }
  }
}
