locals {
  bucket_name = "data-lake-prod-${var.aws_account_id}"
}

module "iam" {
  source       = "../modules/iam"
  project_name = var.project_name
}

# --- SNS topics ---

resource "aws_sns_topic" "success" {
  name = "${var.project_name}-pipeline-success"
}

resource "aws_sns_topic" "failure" {
  name = "${var.project_name}-pipeline-failure"
}

resource "aws_sns_topic_subscription" "success_email" {
  topic_arn = aws_sns_topic.success.arn
  protocol  = "email"
  endpoint  = var.notification_email
}

resource "aws_sns_topic_subscription" "failure_email" {
  topic_arn = aws_sns_topic.failure.arn
  protocol  = "email"
  endpoint  = var.notification_email
}

# --- DynamoDB table ---

resource "aws_dynamodb_table" "execution_log" {
  name         = "PipelineExecutionLog"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "execution_id"

  attribute {
    name = "execution_id"
    type = "S"
  }
}

# --- Lambda zip archives (auto-built from source) ---

data "archive_file" "validate" {
  type        = "zip"
  source_dir  = "${path.module}/functions/validate"
  output_path = "${path.module}/functions/validate.zip"
}

data "archive_file" "quality_check" {
  type        = "zip"
  source_dir  = "${path.module}/functions/quality_check"
  output_path = "${path.module}/functions/quality_check.zip"
}

data "archive_file" "log_execution" {
  type        = "zip"
  source_dir  = "${path.module}/functions/log_execution"
  output_path = "${path.module}/functions/log_execution.zip"
}

# --- Lambda function: validate input ---

resource "aws_lambda_function" "validate" {
  function_name = "${var.project_name}-pipeline-validate"
  role          = module.iam.lambda_execution_role_arn
  runtime       = "python3.12"
  handler       = "index.handler"
  timeout       = 30

  filename         = data.archive_file.validate.output_path
  source_code_hash = data.archive_file.validate.output_base64sha256
}

# --- Lambda function: data quality check ---

resource "aws_lambda_function" "quality_check" {
  function_name = "${var.project_name}-pipeline-quality-check"
  role          = module.iam.lambda_execution_role_arn
  runtime       = "python3.12"
  handler       = "index.handler"
  timeout       = 60

  filename         = data.archive_file.quality_check.output_path
  source_code_hash = data.archive_file.quality_check.output_base64sha256
}

# --- Lambda function: log execution to DynamoDB ---

resource "aws_lambda_function" "log_execution" {
  function_name = "${var.project_name}-pipeline-log-execution"
  role          = module.iam.lambda_execution_role_arn
  runtime       = "python3.12"
  handler       = "index.handler"
  timeout       = 30

  filename         = data.archive_file.log_execution.output_path
  source_code_hash = data.archive_file.log_execution.output_base64sha256

  environment {
    variables = {
      DYNAMODB_TABLE = aws_dynamodb_table.execution_log.name
    }
  }
}

# --- IAM: grant Step Functions permission to publish to SNS ---

resource "aws_iam_role_policy" "sfn_sns_publish" {
  name = "${var.project_name}-sfn-sns-publish"
  role = module.iam.step_functions_role_name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "sns:Publish"
      Resource = [aws_sns_topic.success.arn, aws_sns_topic.failure.arn]
    }]
  })
}

# --- CloudWatch log group ---

resource "aws_cloudwatch_log_group" "sfn" {
  name              = "/aws/states/${var.project_name}-pipeline"
  retention_in_days = 7
}

# --- Step Functions state machine ---

resource "aws_sfn_state_machine" "pipeline" {
  name     = "${var.project_name}-data-pipeline"
  role_arn = module.iam.step_functions_role_arn
  type     = "STANDARD"

  definition = templatefile(
    "${path.module}/state-machines/pipeline.asl.json",
    {
      validate_lambda_arn      = aws_lambda_function.validate.arn
      quality_check_lambda_arn = aws_lambda_function.quality_check.arn
      log_execution_lambda_arn = aws_lambda_function.log_execution.arn
      sns_success_arn          = aws_sns_topic.success.arn
      sns_failure_arn          = aws_sns_topic.failure.arn
    }
  )

  logging_configuration {
    log_destination        = "${aws_cloudwatch_log_group.sfn.arn}:*"
    include_execution_data = true
    level                  = "ALL"
  }
}
