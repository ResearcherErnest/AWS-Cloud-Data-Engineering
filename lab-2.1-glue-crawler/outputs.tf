output "raw_catalog_database" {
  description = "Glue catalog database name for raw zone"
  value       = aws_glue_catalog_database.raw_data.name
}

output "processed_catalog_database" {
  description = "Glue catalog database name for processed zone"
  value       = aws_glue_catalog_database.processed_data.name
}

output "raw_crawler_name" {
  description = "Name of the raw-zone Glue crawler"
  value       = aws_glue_crawler.raw_crawler.name
}

output "processed_crawler_name" {
  description = "Name of the processed-zone Glue crawler"
  value       = aws_glue_crawler.processed_crawler.name
}

output "athena_workgroup_name" {
  description = "Athena workgroup name"
  value       = aws_athena_workgroup.lab.name
}

output "athena_results_location" {
  description = "S3 URI where Athena query results are stored"
  value       = "s3://data-lake-prod-logs-${var.aws_account_id}/athena-results/"
}

output "test_customers_s3_uri" {
  description = "S3 URI of the test_customers CSV (raw/customers/ prefix)"
  value       = "s3://${aws_s3_object.test_customers_csv.bucket}/${aws_s3_object.test_customers_csv.key}"
}

output "test_orders_s3_uri" {
  description = "S3 URI of the test_orders CSV (raw/orders/ prefix)"
  value       = "s3://${aws_s3_object.test_orders_csv.bucket}/${aws_s3_object.test_orders_csv.key}"
}

output "test_customers_table" {
  description = "Glue catalog table name for test_customers (6 columns)"
  value       = aws_glue_catalog_table.test_customers.name
}

output "test_orders_table" {
  description = "Glue catalog table name for test_orders (5 columns)"
  value       = aws_glue_catalog_table.test_orders.name
}
