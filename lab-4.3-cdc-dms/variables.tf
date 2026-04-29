variable "aws_region"     { type = string; default = "us-east-1" }
variable "project_name"   { type = string; default = "aws-progressive-labs" }
variable "environment"    { type = string; default = "lab" }
variable "aws_account_id" { type = string }

variable "rds_master_password" {
  type      = string
  sensitive = true
}

variable "rds_master_username" {
  type    = string
  default = "admin"
}
