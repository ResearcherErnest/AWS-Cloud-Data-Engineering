output "data_engineer_role_arn" {
  description = "ARN of the DataEngineer IAM role"
  value       = module.iam.data_engineer_role_arn
}

output "glue_service_role_arn" {
  description = "ARN of the Glue service role"
  value       = module.iam.glue_service_role_arn
}

output "lambda_execution_role_arn" {
  description = "ARN of the Lambda execution role"
  value       = module.iam.lambda_execution_role_arn
}

output "redshift_role_arn" {
  description = "ARN of the Redshift service role"
  value       = module.iam.redshift_role_arn
}

output "analyst_readonly_role_arn" {
  description = "ARN of the read-only analyst role"
  value       = module.iam.analyst_readonly_role_arn
}

output "firehose_delivery_role_arn" {
  description = "ARN of the Firehose delivery role"
  value       = module.iam.firehose_delivery_role_arn
}

output "step_functions_role_arn" {
  description = "ARN of the Step Functions execution role"
  value       = module.iam.step_functions_role_arn
}

output "datalake_bucket_access_policy_arn" {
  description = "ARN of the custom data-lake bucket access policy"
  value       = module.iam.datalake_bucket_access_policy_arn
}
