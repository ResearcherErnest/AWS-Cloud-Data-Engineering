output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "vpc_cidr" {
  description = "VPC CIDR block"
  value       = module.vpc.vpc_cidr
}

output "public_subnet_ids" {
  description = "Map of public subnet IDs keyed by AZ shortname"
  value       = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  description = "Map of private subnet IDs keyed by AZ shortname"
  value       = module.vpc.private_subnet_ids
}

output "private_subnet_id_list" {
  description = "Ordered list of private subnet IDs (for subnet groups)"
  value       = module.vpc.private_subnet_id_list
}

output "nat_gateway_id" {
  description = "NAT Gateway ID (null when enable_nat_gateway = false)"
  value       = module.vpc.nat_gateway_id
}

output "s3_endpoint_id" {
  description = "S3 VPC Gateway endpoint ID"
  value       = module.vpc.s3_endpoint_id
}

output "secretsmanager_endpoint_id" {
  description = "Secrets Manager VPC Interface endpoint ID"
  value       = aws_vpc_endpoint.secretsmanager.id
}

output "public_nat_sg_id" {
  description = "Public/NAT security group ID"
  value       = module.security_groups.public_nat_sg_id
}

output "private_compute_sg_id" {
  description = "Private compute security group ID"
  value       = module.security_groups.private_compute_sg_id
}

output "private_db_sg_id" {
  description = "Private database security group ID"
  value       = module.security_groups.private_db_sg_id
}
