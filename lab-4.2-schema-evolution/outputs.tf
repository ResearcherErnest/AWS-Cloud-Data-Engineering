output "glue_registry_arn" { value = aws_glue_registry.lab.arn }
output "schema_arn"        { value = aws_glue_schema.customer_schema.arn }
output "glue_job_name"     { value = aws_glue_job.customer_schema_validation.name }
