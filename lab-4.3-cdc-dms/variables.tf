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
  type = string
}

variable "enable_real_dms" {
  type        = bool
  default     = false
  description = "Set true to create the advanced real RDS + DMS CDC stack. The core lab uses simulated CDC files."
}

variable "rds_master_password" {
  type        = string
  default     = null
  sensitive   = true
  description = "Required only when enable_real_dms is true."
}

variable "rds_master_username" {
  type    = string
  default = "admin"
}
