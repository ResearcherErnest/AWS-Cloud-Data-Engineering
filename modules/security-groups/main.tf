resource "aws_security_group" "public_nat" {
  name        = "${var.project_name}-sg-public-nat"
  description = "Allow HTTPS outbound; used by NAT/public-facing resources"
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTPS from VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project_name}-sg-public-nat" }
}

resource "aws_security_group" "private_compute" {
  name        = "${var.project_name}-sg-private-compute"
  description = "Private compute layer - EC2, Glue, EMR workers"
  vpc_id      = var.vpc_id

  ingress {
    description = "Self-referencing rule"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true
  }

  ingress {
    description     = "From public-nat SG"
    from_port       = 0
    to_port         = 0
    protocol        = "-1"
    security_groups = [aws_security_group.public_nat.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project_name}-sg-private-compute" }
}

resource "aws_security_group" "private_db" {
  name        = "${var.project_name}-sg-private-db"
  description = "Database layer - Redshift 5439, RDS MySQL 3306, PostgreSQL 5432"
  vpc_id      = var.vpc_id

  ingress {
    description     = "MySQL from compute"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.private_compute.id]
  }

  ingress {
    description     = "PostgreSQL from compute"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.private_compute.id]
  }

  ingress {
    description     = "Redshift from compute"
    from_port       = 5439
    to_port         = 5439
    protocol        = "tcp"
    security_groups = [aws_security_group.private_compute.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project_name}-sg-private-db" }
}
