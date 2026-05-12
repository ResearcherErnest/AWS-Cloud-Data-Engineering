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

variable "ec2_key_pair_name" {
  type        = string
  description = "Name of an existing EC2 Key Pair for SSH access (optional)"
  default     = ""
}

variable "sns_email" {
  type        = string
  description = "Email address to subscribe to DataSync failure alerts (optional). Leave empty to skip."
  default     = ""
}
