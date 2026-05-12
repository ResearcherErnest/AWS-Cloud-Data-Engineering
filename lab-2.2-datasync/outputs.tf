output "datasync_task_arn" {
  description = "ARN of the DataSync task (raw -> processed)"
  value       = aws_datasync_task.raw_to_processed.arn
}

output "datasync_task_id" {
  description = "DataSync task ID"
  value       = aws_datasync_task.raw_to_processed.id
}

output "test_server_instance_id" {
  description = "EC2 instance ID of the test server"
  value       = aws_instance.datasync_test_server.id
}

output "sns_topic_arn" {
  description = "SNS topic ARN for DataSync failure alerts"
  value       = aws_sns_topic.datasync_notifications.arn
}

output "cloudwatch_alarm_arn" {
  description = "ARN of the CloudWatch alarm for DataSync task failures"
  value       = aws_cloudwatch_metric_alarm.datasync_failure.arn
}

output "cloudwatch_log_group_name" {
  description = "CloudWatch log group name for DataSync task logs"
  value       = aws_cloudwatch_log_group.datasync.name
}

output "s3_raw_data_keys" {
  description = "S3 keys of the initial sample data files uploaded to raw/"
  value = [
    aws_s3_object.customer_master.key,
    aws_s3_object.sales_history.key,
    aws_s3_object.transaction_log.key,
  ]
}
