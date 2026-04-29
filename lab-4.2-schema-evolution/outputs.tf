output "glue_registry_arn"  { value = aws_glue_registry.lab.arn }
output "schema_arn"         { value = aws_glue_schema.customer_events.arn }
output "glue_job_name"      { value = aws_glue_job.schema_evolution_job.name }
