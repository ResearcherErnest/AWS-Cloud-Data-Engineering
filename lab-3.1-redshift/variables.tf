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
  type        = string
  description = "Redshift admin password (min 8 chars, upper+lower+number)"
  sensitive   = true
}

variable "redshift_master_username" {
  type    = string
  default = "awsadmin"
}

variable "redshift_node_type" {
  type    = string
  default = "ra3.xlplus"
}

variable "redshift_number_of_nodes" {
  type    = number
  default = 2
}
