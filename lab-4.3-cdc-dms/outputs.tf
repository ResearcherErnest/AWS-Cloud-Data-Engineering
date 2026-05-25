output "rds_endpoint" {
  value = var.enable_real_dms ? aws_db_instance.source[0].address : null
}

output "dms_instance_arn" {
  value = var.enable_real_dms ? aws_dms_replication_instance.cdc[0].replication_instance_arn : null
}

output "dms_task_arn" {
  value = var.enable_real_dms ? data.external.dms_task[0].result["arn"] : null
}

output "s3_source_data_path" { value = "s3://${local.bucket_name}/cdc/orders/source/" }
output "s3_changes_path" { value = "s3://${local.bucket_name}/cdc/orders/changes/" }
output "s3_merged_output_path" { value = "s3://${local.bucket_name}/cdc/orders/merged/" }
output "s3_dms_output_path" { value = "s3://${local.bucket_name}/cdc/orders/" }

output "glue_job_name" { value = aws_glue_job.order_cdc_merge.name }
output "glue_log_group" { value = aws_cloudwatch_log_group.glue_cdc_merge.name }
