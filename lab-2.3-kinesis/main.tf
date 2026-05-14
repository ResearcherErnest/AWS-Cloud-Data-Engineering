locals {
  bucket_name = "data-lake-prod-${var.aws_account_id}"
}

module "iam" {
  source       = "../modules/iam"
  project_name = var.project_name
}

# --- S3 streaming-data folder (Firehose delivery target) ---

resource "aws_s3_object" "streaming_folder" {
  bucket  = local.bucket_name
  key     = "streaming-data/"
  content = ""
}

# --- Kinesis Data Stream ---

resource "aws_kinesis_stream" "user_events" {
  name             = "${var.project_name}-user-events"
  shard_count      = var.kinesis_shard_count
  retention_period = 24

  stream_mode_details {
    stream_mode = "PROVISIONED"
  }

  encryption_type = "KMS"
  kms_key_id      = "alias/aws/kinesis"
}

# --- Kinesis Firehose delivery stream (Kinesis -> S3) ---

resource "aws_kinesis_firehose_delivery_stream" "to_s3" {
  name        = "${var.project_name}-events-to-s3"
  destination = "extended_s3"

  kinesis_source_configuration {
    kinesis_stream_arn = aws_kinesis_stream.user_events.arn
    role_arn           = module.iam.firehose_delivery_role_arn
  }

  extended_s3_configuration {
    role_arn            = module.iam.firehose_delivery_role_arn
    bucket_arn          = "arn:aws:s3:::${local.bucket_name}"
    prefix              = "streaming-data/year=!{timestamp:yyyy}/month=!{timestamp:MM}/day=!{timestamp:dd}/"
    error_output_prefix = "streaming-errors/!{firehose:error-output-type}/year=!{timestamp:yyyy}/month=!{timestamp:MM}/day=!{timestamp:dd}/"

    buffering_size     = 5
    buffering_interval = 60
    compression_format = "GZIP"

    cloudwatch_logging_options {
      enabled         = true
      log_group_name  = aws_cloudwatch_log_group.firehose.name
      log_stream_name = "S3Delivery"
    }
  }
}

# --- CloudWatch monitoring ---

resource "aws_cloudwatch_log_group" "firehose" {
  name              = "/aws/kinesisfirehose/${var.project_name}"
  retention_in_days = 7
}

resource "aws_cloudwatch_dashboard" "streaming" {
  dashboard_name = "${var.project_name}-streaming"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6
        properties = {
          title  = "Kinesis Stream - Records"
          region = var.aws_region
          period = 60
          metrics = [
            ["AWS/Kinesis", "IncomingRecords", "StreamName", aws_kinesis_stream.user_events.name],
            ["AWS/Kinesis", "GetRecords.Records", "StreamName", aws_kinesis_stream.user_events.name],
          ]
          view = "timeSeries"
          stat = "Sum"
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6
        properties = {
          title  = "Firehose - Delivery"
          region = var.aws_region
          period = 60
          metrics = [
            ["AWS/Firehose", "DeliveryToS3.Records", "DeliveryStreamName", aws_kinesis_firehose_delivery_stream.to_s3.name],
            ["AWS/Firehose", "DeliveryToS3.Success", "DeliveryStreamName", aws_kinesis_firehose_delivery_stream.to_s3.name],
          ]
          view = "timeSeries"
          stat = "Sum"
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 6
        width  = 12
        height = 6
        properties = {
          title  = "Kinesis - Iterator Age (Latency)"
          region = var.aws_region
          period = 60
          metrics = [
            ["AWS/Kinesis", "GetRecords.IteratorAgeMilliseconds", "StreamName", aws_kinesis_stream.user_events.name],
          ]
          view = "timeSeries"
          stat = "Maximum"
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 6
        width  = 12
        height = 6
        properties = {
          title  = "Kinesis - Throttling"
          region = var.aws_region
          period = 60
          metrics = [
            ["AWS/Kinesis", "ReadProvisionedThroughputExceeded", "StreamName", aws_kinesis_stream.user_events.name],
            ["AWS/Kinesis", "WriteProvisionedThroughputExceeded", "StreamName", aws_kinesis_stream.user_events.name],
          ]
          view = "timeSeries"
          stat = "Sum"
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 12
        width  = 12
        height = 6
        properties = {
          title  = "Kinesis Stream - Bytes"
          region = var.aws_region
          period = 60
          metrics = [
            ["AWS/Kinesis", "IncomingBytes", "StreamName", aws_kinesis_stream.user_events.name],
            ["AWS/Kinesis", "GetRecords.Bytes", "StreamName", aws_kinesis_stream.user_events.name],
          ]
          view = "timeSeries"
          stat = "Sum"
        }
      },
    ]
  })
}
