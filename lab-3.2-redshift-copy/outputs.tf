output "redshift_endpoint" {
  value = "${aws_redshift_cluster.data_warehouse.endpoint}:${aws_redshift_cluster.data_warehouse.port}"
}

output "redshift_cluster_id" {
  value = aws_redshift_cluster.data_warehouse.cluster_identifier
}

output "spectrum_glue_database" {
  value = aws_glue_catalog_database.spectrum.name
}

output "redshift_iam_role_arn" {
  value = module.iam.redshift_role_arn
}
