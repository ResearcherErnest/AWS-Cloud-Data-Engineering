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
