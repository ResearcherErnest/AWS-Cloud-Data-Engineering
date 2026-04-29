variable "aws_account_id" {
  type        = string
  description = "AWS account ID used in globally-unique bucket names"
}

variable "project_name" {
  type    = string
  default = "aws-progressive-labs"
}

variable "allowed_role_arns" {
  type        = list(string)
  description = "IAM role ARNs granted read/write access to the data lake bucket"
  default     = []
}
