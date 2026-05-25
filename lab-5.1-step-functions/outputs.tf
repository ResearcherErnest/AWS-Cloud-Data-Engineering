output "state_machine_arn" { value = aws_sfn_state_machine.pipeline.arn }
output "state_machine_name" { value = aws_sfn_state_machine.pipeline.name }
output "validate_lambda_arn" { value = aws_lambda_function.validate.arn }
output "quality_check_lambda_arn" { value = aws_lambda_function.quality_check.arn }
output "log_execution_lambda_arn" { value = aws_lambda_function.log_execution.arn }
output "dynamodb_table_name" { value = aws_dynamodb_table.execution_log.name }
output "sns_success_arn" { value = aws_sns_topic.success.arn }
output "sns_failure_arn" { value = aws_sns_topic.failure.arn }
