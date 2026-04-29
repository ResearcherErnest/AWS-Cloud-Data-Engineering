output "redshift_cluster_id" {
  description = "Redshift cluster identifier"
  value       = aws_redshift_cluster.data_warehouse.cluster_identifier
}

output "redshift_endpoint" {
  description = "Redshift cluster endpoint (host:port)"
  value       = "${aws_redshift_cluster.data_warehouse.endpoint}:${aws_redshift_cluster.data_warehouse.port}"
}

output "redshift_database_name" {
  description = "Redshift default database"
  value       = aws_redshift_cluster.data_warehouse.database_name
}

output "redshift_iam_role_arn" {
  description = "IAM role ARN attached to the Redshift cluster"
  value       = module.iam.redshift_role_arn
}

output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "private_db_sg_id" {
  description = "Private DB security group ID"
  value       = module.security_groups.private_db_sg_id
}
