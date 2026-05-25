"""Write pipeline execution results to DynamoDB for auditing."""

import json
import os
from datetime import datetime, timezone

import boto3

dynamodb = boto3.resource("dynamodb")


def handler(event, context):
    table = dynamodb.Table(os.environ["DYNAMODB_TABLE"])

    execution_id = event.get("execution_id", context.aws_request_id)
    status = event.get("status", "UNKNOWN")

    item = {
        "execution_id": execution_id,
        "status": status,
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "details": json.dumps(event, default=str),
    }

    table.put_item(Item=item)

    return {
        "logged": True,
        "execution_id": execution_id,
        "timestamp": item["timestamp"],
    }
