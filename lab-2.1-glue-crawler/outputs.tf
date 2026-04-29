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
