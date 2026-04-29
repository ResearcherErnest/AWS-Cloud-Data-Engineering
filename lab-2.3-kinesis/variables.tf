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

variable "kinesis_shard_count" {
  type        = number
  default     = 4
  description = "Number of Kinesis shards (4 shards = 4 MB/s ingest, $0.015/shard/hr)"
}
