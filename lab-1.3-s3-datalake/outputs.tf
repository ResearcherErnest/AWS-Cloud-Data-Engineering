output "data_lake_bucket_name" {
  description = "Name of the main data lake S3 bucket"
  value       = module.s3_datalake.bucket_name
}

output "data_lake_bucket_arn" {
  description = "ARN of the main data lake S3 bucket"
  value       = module.s3_datalake.bucket_arn
}

output "logs_bucket_name" {
  description = "Name of the access-log bucket"
  value       = module.s3_datalake.logs_bucket_name
}

output "cloudtrail_name" {
  description = "Name of the CloudTrail trail"
  value       = aws_cloudtrail.data_lake_audit.name
}

output "glue_service_role_arn" {
  description = "Glue service role ARN (used by downstream labs)"
  value       = data.aws_iam_role.glue_service.arn
}
