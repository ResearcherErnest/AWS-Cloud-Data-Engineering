output "mwaa_environment_arn"    { value = aws_mwaa_environment.airflow.arn }
output "mwaa_webserver_url"      { value = aws_mwaa_environment.airflow.webserver_url }
output "mwaa_dag_bucket_name"    { value = aws_s3_bucket.mwaa.id }
