output "redshift_endpoint" {
  value = aws_redshift_cluster.data_warehouse.endpoint
}

output "redshift_cluster_id" {
  value = aws_redshift_cluster.data_warehouse.cluster_identifier
}
