output "dynamodb_table_name"  { value = aws_dynamodb_table.analytics.name }
output "lambda_function_name" { value = aws_lambda_function.analytics_processor.name }
output "api_endpoint"         { value = "${aws_apigatewayv2_stage.prod.invoke_url}/events" }
output "kinesis_stream_name"  { value = aws_kinesis_stream.events.name }
