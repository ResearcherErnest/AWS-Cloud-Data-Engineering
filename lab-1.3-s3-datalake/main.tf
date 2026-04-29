module "iam" {
  source       = "../modules/iam"
  project_name = var.project_name
}

module "s3_datalake" {
  source         = "../modules/s3-datalake"
  project_name   = var.project_name
  aws_account_id = var.aws_account_id

  allowed_role_arns = [
    module.iam.data_engineer_role_arn,
    module.iam.glue_service_role_arn,
    module.iam.redshift_role_arn,
  ]
}

# --- CloudTrail for S3 data events ---

resource "aws_cloudtrail" "data_lake_audit" {
  name                          = "${var.project_name}-datalake-trail"
  s3_bucket_name                = module.s3_datalake.logs_bucket_name
  s3_key_prefix                 = "cloudtrail"
  include_global_service_events = false
  is_multi_region_trail         = false
  enable_log_file_validation    = true

  event_selector {
    read_write_type           = "All"
    include_management_events = false

    data_resource {
      type   = "AWS::S3::Object"
      values = ["${module.s3_datalake.bucket_arn}/"]
    }
  }

  depends_on = [module.s3_datalake]
}

# --- Test data upload ---

resource "aws_s3_object" "test_customers" {
  bucket       = module.s3_datalake.bucket_name
  key          = "raw/test_customers.csv"
  content_type = "text/csv"
  source       = "${path.module}/data/test_customers.csv"

  server_side_encryption = "AES256"
}
