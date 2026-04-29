output "redshift_endpoint" {
  value = "${aws_redshift_cluster.data_warehouse.endpoint}:${aws_redshift_cluster.data_warehouse.port}"
}

output "redshift_cluster_id" {
  value = aws_redshift_cluster.data_warehouse.cluster_identifier
}
