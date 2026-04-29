variable "project_name" {
  type    = string
  default = "aws-progressive-labs"
}

variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "public_subnets" {
  type = map(object({ cidr = string, az = string }))
  default = {
    "1a" = { cidr = "10.0.1.0/24", az = "us-east-1a" }
  }
}

variable "private_subnets" {
  type = map(object({ cidr = string, az = string }))
  default = {
    "1a" = { cidr = "10.0.2.0/24", az = "us-east-1a" }
    "1b" = { cidr = "10.0.3.0/24", az = "us-east-1b" }
  }
}

variable "enable_nat_gateway" {
  type    = bool
  default = false
}
