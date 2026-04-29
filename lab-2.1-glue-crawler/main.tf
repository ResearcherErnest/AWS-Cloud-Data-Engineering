locals {
  bucket_name = "data-lake-prod-${var.aws_account_id}"
}

module "iam" {
  source       = "../modules/iam"
  project_name = var.project_name
}

# --- Glue Data Catalog databases ---

resource "aws_glue_catalog_database" "raw_data" {
  name        = "${var.project_name}_raw"
  description = "Catalog database for raw zone S3 data"
}

resource "aws_glue_catalog_database" "processed_data" {
  name        = "${var.project_name}_processed"
  description = "Catalog database for processed zone S3 data"
}

# --- Glue Crawlers ---

resource "aws_glue_crawler" "raw_crawler" {
  name          = "${var.project_name}-raw-crawler"
  database_name = aws_glue_catalog_database.raw_data.name
  role          = module.iam.glue_service_role_arn
  description   = "Crawls raw/ prefix and infers schema into the raw catalog"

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
  name        = "${var.project_name}-lab-workgroup"
  description = "Athena workgroup for lab queries"
  state       = "ENABLED"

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
