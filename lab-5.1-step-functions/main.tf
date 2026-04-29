locals {
  bucket_name = "data-lake-prod-${var.aws_account_id}"
}

module "iam" {
  source       = "../modules/iam"
  project_name = var.project_name
}

# --- Lambda function: validate input ---

resource "aws_lambda_function" "validate" {
  function_name = "${var.project_name}-pipeline-validate"
  role          = module.iam.lambda_execution_role_arn
  runtime       = "python3.12"
  handler       = "index.handler"
  timeout       = 30

  filename         = "${path.module}/functions/validate.zip"
  source_code_hash = filebase64sha256("${path.module}/functions/validate.zip")
}

# --- Lambda function: run ETL ---

resource "aws_lambda_function" "run_etl" {
  function_name = "${var.project_name}-pipeline-run-etl"
  role          = module.iam.lambda_execution_role_arn
  runtime       = "python3.12"
  handler       = "index.handler"
  timeout       = 300

  filename         = "${path.module}/functions/run_etl.zip"
  source_code_hash = filebase64sha256("${path.module}/functions/run_etl.zip")

  environment {
    variables = {
      GLUE_JOB_NAME = "${var.project_name}-pyspark-etl"
    }
  }
}

# --- Lambda function: notify on completion ---

resource "aws_lambda_function" "notify" {
  function_name = "${var.project_name}-pipeline-notify"
  role          = module.iam.lambda_execution_role_arn
  runtime       = "python3.12"
  handler       = "index.handler"
  timeout       = 30

  filename         = "${path.module}/functions/notify.zip"
  source_code_hash = filebase64sha256("${path.module}/functions/notify.zip")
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

  definition = templatefile(
    "${path.module}/state-machines/pipeline.asl.json",
    {
      validate_lambda_arn = aws_lambda_function.validate.arn
      run_etl_lambda_arn  = aws_lambda_function.run_etl.arn
      notify_lambda_arn   = aws_lambda_function.notify.arn
    }
  )

  logging_configuration {
    log_destination        = "${aws_cloudwatch_log_group.sfn.arn}:*"
    include_execution_data = true
    level                  = "ALL"
  }
}
