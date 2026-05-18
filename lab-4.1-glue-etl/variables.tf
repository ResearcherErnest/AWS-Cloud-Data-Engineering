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
  description = "12-digit AWS account ID"
  type        = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "aws_account_id must be exactly 12 numeric digits."
  }
}
