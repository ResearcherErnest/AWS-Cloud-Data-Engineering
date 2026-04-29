variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "project_name" {
  type    = string
  default = "aws-progressive-labs"
}

variable "environment" {
  type    = string
  default = "lab"
}

variable "aws_account_id" {
  type        = string
  description = "Your 12-digit AWS account ID"
}

variable "redshift_master_password" {
  type      = string
  sensitive = true
}

variable "redshift_master_username" {
  type    = string
  default = "admin"
}
