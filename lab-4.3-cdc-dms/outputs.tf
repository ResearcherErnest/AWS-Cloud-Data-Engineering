output "rds_endpoint"              { value = aws_db_instance.source.address }
output "dms_instance_arn"          { value = aws_dms_replication_instance.cdc.replication_instance_arn }
output "dms_task_arn"              { value = aws_dms_replication_task.cdc_task.replication_task_arn }
output "cdc_s3_output_prefix"      { value = "s3://${local.bucket_name}/cdc-output/" }
