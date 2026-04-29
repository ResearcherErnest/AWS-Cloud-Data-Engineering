variable "aws_region"     { type = string; default = "us-east-1" }
variable "project_name"   { type = string; default = "aws-progressive-labs" }
variable "environment"    { type = string; default = "lab" }
variable "aws_account_id" { type = string }

variable "emr_key_pair" {
  type    = string
  default = ""
  description = "EC2 key pair name for EMR SSH access (optional)"
}
