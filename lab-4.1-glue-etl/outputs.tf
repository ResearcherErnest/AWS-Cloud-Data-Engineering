output "glue_job_name"      { value = aws_glue_job.etl_job.name }
output "glue_job_arn"       { value = aws_glue_job.etl_job.arn }
output "etl_script_s3_path" { value = "s3://${local.bucket_name}/${local.script_key}" }
output "glue_database_name" { value = aws_glue_catalog_database.processed.name }
