output "data_engineer_role_arn" {
  value = aws_iam_role.data_engineer.arn
}

output "glue_service_role_arn" {
  value = aws_iam_role.glue_service.arn
}

output "glue_service_role_name" {
  value = aws_iam_role.glue_service.name
}

output "lambda_execution_role_arn" {
  value = aws_iam_role.lambda_execution.arn
}

output "redshift_role_arn" {
  value = aws_iam_role.redshift.arn
}

output "analyst_readonly_role_arn" {
  value = aws_iam_role.analyst_readonly.arn
}

output "firehose_delivery_role_arn" {
  value = aws_iam_role.firehose_delivery.arn
}

output "step_functions_role_arn" {
  value = aws_iam_role.step_functions.arn
}

output "step_functions_role_name" {
  value = aws_iam_role.step_functions.name
}

output "datalake_bucket_access_policy_arn" {
  value = aws_iam_policy.datalake_bucket_access.arn
}
