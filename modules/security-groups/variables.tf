variable "project_name" {
  type    = string
  default = "aws-progressive-labs"
}

variable "vpc_id" {
  type = string
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}
