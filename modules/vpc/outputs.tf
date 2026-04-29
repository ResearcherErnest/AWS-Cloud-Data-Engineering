output "vpc_id" {
  value = aws_vpc.this.id
}

output "vpc_cidr" {
  value = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  value = { for k, v in aws_subnet.public : k => v.id }
}

output "private_subnet_ids" {
  value = { for k, v in aws_subnet.private : k => v.id }
}

output "private_subnet_id_list" {
  value = [for v in aws_subnet.private : v.id]
}

output "public_subnet_id_list" {
  value = [for v in aws_subnet.public : v.id]
}

output "nat_gateway_id" {
  value = var.enable_nat_gateway ? aws_nat_gateway.this[0].id : null
}

output "private_route_table_id" {
  value = aws_route_table.private.id
}

output "s3_endpoint_id" {
  value = aws_vpc_endpoint.s3.id
}
