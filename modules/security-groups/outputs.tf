output "public_nat_sg_id" {
  value = aws_security_group.public_nat.id
}

output "private_compute_sg_id" {
  value = aws_security_group.private_compute.id
}

output "private_db_sg_id" {
  value = aws_security_group.private_db.id
}
