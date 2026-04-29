module "iam" {
  source       = "../modules/iam"
  project_name = var.project_name
}

# --- DynamoDB analytics table ---

resource "aws_dynamodb_table" "analytics" {
  name         = "${var.project_name}-analytics"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "pk"
  range_key    = "sk"

  attribute {
    name = "pk"
    type = "S"
  }

  attribute {
    name = "sk"
    type = "S"
  }

  attribute {
    name = "event_type"
    type = "S"
  }

  global_secondary_index {
    name            = "event_type-index"
    hash_key        = "event_type"
    range_key       = "sk"
    projection_type = "ALL"
  }

  ttl {
    attribute_name = "expire_at"
    enabled        = true
  }

  point_in_time_recovery { enabled = true }
  server_side_encryption { enabled = true }

  tags = { Name = "${var.project_name}-analytics" }
}

# --- Kinesis stream (source for Lambda trigger) ---

resource "aws_kinesis_stream" "events" {
  name             = "${var.project_name}-analytics-events"
  shard_count      = 1
  retention_period = 24
  stream_mode_details { stream_mode = "PROVISIONED" }
}

# --- Lambda processor ---

resource "aws_lambda_function" "analytics_processor" {
  function_name = "${var.project_name}-analytics-processor"
  role          = module.iam.lambda_execution_role_arn
  runtime       = "python3.12"
  handler       = "index.handler"
  timeout       = 60
  memory_size   = 256

  filename         = "${path.module}/functions/processor.zip"
  source_code_hash = filebase64sha256("${path.module}/functions/processor.zip")

  environment {
    variables = {
      DYNAMODB_TABLE = aws_dynamodb_table.analytics.name
      AWS_REGION_VAR = var.aws_region
    }
  }
}

# --- Kinesis -> Lambda event source mapping ---

resource "aws_lambda_event_source_mapping" "kinesis_to_lambda" {
  event_source_arn  = aws_kinesis_stream.events.arn
  function_name     = aws_lambda_function.analytics_processor.arn
  starting_position = "LATEST"
  batch_size        = 100

  filter_criteria {
    filter {
      pattern = jsonencode({ data = { event_type = [{ exists = true }] } })
    }
  }
}

# --- API Gateway v2 (HTTP API) ---

resource "aws_apigatewayv2_api" "analytics_api" {
  name          = "${var.project_name}-analytics-api"
  protocol_type = "HTTP"
  description   = "HTTP API for querying the analytics DynamoDB table"

  cors_configuration {
    allow_origins = ["*"]
    allow_methods = ["GET", "POST"]
    allow_headers = ["Content-Type"]
  }
}

resource "aws_apigatewayv2_integration" "lambda" {
  api_id                 = aws_apigatewayv2_api.analytics_api.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.analytics_processor.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "get_events" {
  api_id    = aws_apigatewayv2_api.analytics_api.id
  route_key = "GET /events"
  target    = "integrations/${aws_apigatewayv2_integration.lambda.id}"
}

resource "aws_apigatewayv2_route" "post_event" {
  api_id    = aws_apigatewayv2_api.analytics_api.id
  route_key = "POST /events"
  target    = "integrations/${aws_apigatewayv2_integration.lambda.id}"
}

resource "aws_apigatewayv2_stage" "prod" {
  api_id      = aws_apigatewayv2_api.analytics_api.id
  name        = "prod"
  auto_deploy = true
}

resource "aws_lambda_permission" "api_gateway" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.analytics_processor.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.analytics_api.execution_arn}/*/*"
}

# --- CloudWatch dashboard ---

resource "aws_cloudwatch_dashboard" "analytics" {
  dashboard_name = "${var.project_name}-realtime-analytics"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0; y = 0; width = 12; height = 6
        properties = {
          title   = "Lambda Invocations"
          metrics = [["AWS/Lambda", "Invocations", "FunctionName", aws_lambda_function.analytics_processor.function_name]]
          period  = 60; stat = "Sum"; view = "timeSeries"
        }
      },
      {
        type   = "metric"
        x      = 12; y = 0; width = 12; height = 6
        properties = {
          title   = "DynamoDB ConsumedWriteCapacityUnits"
          metrics = [["AWS/DynamoDB", "ConsumedWriteCapacityUnits", "TableName", aws_dynamodb_table.analytics.name]]
          period  = 60; stat = "Sum"; view = "timeSeries"
        }
      },
    ]
  })
}
