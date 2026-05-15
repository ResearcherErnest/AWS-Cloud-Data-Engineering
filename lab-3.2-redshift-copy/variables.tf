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

variable "redshift_node_type" {
  type        = string
  default     = "dc2.large"
  description = "Redshift node type. e.g. dc2.large (single-node dev) or ra3.xlplus (multi-node prod)."
}

variable "redshift_number_of_nodes" {
  type        = number
  default     = 1
  description = "Number of nodes. 1 = single-node cluster. >= 2 = multi-node (required for ra3 types)."
}
