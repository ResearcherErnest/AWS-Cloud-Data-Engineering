variable "aws_region" {
  description = "Region for all lab resources. MWAA is not available in every region."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Prefix for every resource name. Also used by the DAG to locate the Glue crawler and job — change it in dags/data_pipeline_dag.py too."
  type        = string
  default     = "aws-progressive-labs"
}

# NOTE: this lab does not declare `aws_account_id`. The account is resolved at
# plan time from data.aws_caller_identity.current — see main.tf.
