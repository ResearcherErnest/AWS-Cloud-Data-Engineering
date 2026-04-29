"""
Lambda: process Kinesis events and persist to DynamoDB.
Also handles API Gateway GET/POST requests for the analytics HTTP API.
"""

import base64
import json
import os
import time
import uuid

import boto3

dynamodb = boto3.resource("dynamodb")
TABLE_NAME = os.environ["DYNAMODB_TABLE"]
table = dynamodb.Table(TABLE_NAME)


def process_kinesis(records):
    """Write each Kinesis record to DynamoDB."""
    processed = 0
    with table.batch_writer() as batch:
        for record in records:
            data = json.loads(base64.b64decode(record["kinesis"]["data"]).decode("utf-8"))
            event_id = data.get("event_id", str(uuid.uuid4()))
            ts = data.get("timestamp", str(int(time.time())))

            batch.put_item(Item={
                "pk": f"user#{data.get('user_id', 'unknown')}",
                "sk": f"event#{ts}#{event_id}",
                "event_type": data.get("event_type", "unknown"),
                "country": data.get("country", ""),
                "value": str(data.get("value", 0)),
                "raw": json.dumps(data),
                "expire_at": int(time.time()) + 7 * 24 * 3600,  # TTL: 7 days
            })
            processed += 1
    return processed


def handle_api(event):
    """Handle API Gateway HTTP requests."""
    method = event.get("requestContext", {}).get("http", {}).get("method", "GET")
    path   = event.get("rawPath", "/events")

    if method == "GET" and path == "/events":
        resp = table.query(
            IndexName="event_type-index",
            KeyConditionExpression=boto3.dynamodb.conditions.Key("event_type").eq(
                event.get("queryStringParameters", {}).get("type", "page_view")
            ),
            Limit=50,
        )
        return {
            "statusCode": 200,
            "headers": {"Content-Type": "application/json"},
            "body": json.dumps(resp.get("Items", [])),
        }

    if method == "POST":
        body = json.loads(event.get("body", "{}"))
        body["event_id"] = str(uuid.uuid4())
        ts = str(int(time.time()))
        table.put_item(Item={
            "pk": f"user#{body.get('user_id', 'anon')}",
            "sk": f"event#{ts}#{body['event_id']}",
            "event_type": body.get("event_type", "custom"),
            "country": body.get("country", ""),
            "value": str(body.get("value", 0)),
            "raw": json.dumps(body),
            "expire_at": int(time.time()) + 7 * 24 * 3600,
        })
        return {"statusCode": 201, "body": json.dumps({"event_id": body["event_id"]})}

    return {"statusCode": 404, "body": "Not found"}


def handler(event, context):
    if "Records" in event and event["Records"][0].get("eventSource") == "aws:kinesis":
        count = process_kinesis(event["Records"])
        return {"processed": count}

    return handle_api(event)
