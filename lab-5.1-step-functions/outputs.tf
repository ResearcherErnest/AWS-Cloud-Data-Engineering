output "state_machine_arn"  { value = aws_sfn_state_machine.pipeline.arn }
output "state_machine_name" { value = aws_sfn_state_machine.pipeline.name }
output "validate_lambda_arn" { value = aws_lambda_function.validate.arn }
output "run_etl_lambda_arn"  { value = aws_lambda_function.run_etl.arn }
output "notify_lambda_arn"   { value = aws_lambda_function.notify.arn }
