"""Validate that the source S3 path has files available for processing."""

import boto3
import os

s3 = boto3.client("s3")


def handler(event, context):
    bucket = event.get("bucket", os.environ.get("BUCKET_NAME", ""))
    prefix = event.get("prefix", "raw/")

    if not bucket:
        raise ValueError("bucket not provided")

    response = s3.list_objects_v2(Bucket=bucket, Prefix=prefix, MaxKeys=1)
    has_files = response.get("KeyCount", 0) > 0

    return {
        "valid": has_files,
        "bucket": bucket,
        "prefix": prefix,
        "message": f"Found files in s3://{bucket}/{prefix}" if has_files else "No files found",
    }
