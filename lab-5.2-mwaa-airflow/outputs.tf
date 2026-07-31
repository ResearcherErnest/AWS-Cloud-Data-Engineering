output "mwaa_environment_name" { value = aws_mwaa_environment.airflow.name }
output "mwaa_environment_arn" { value = aws_mwaa_environment.airflow.arn }
output "mwaa_webserver_url" { value = aws_mwaa_environment.airflow.webserver_url }
output "mwaa_dag_bucket_name" { value = aws_s3_bucket.mwaa.id }
output "datalake_bucket_name" { value = aws_s3_bucket.datalake.id }
output "glue_crawler_name" { value = aws_glue_crawler.raw.name }
output "glue_job_name" { value = aws_glue_job.pyspark_etl.name }
