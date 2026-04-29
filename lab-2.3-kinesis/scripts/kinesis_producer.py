"""
Kinesis Data Stream producer — sends simulated user-event records.

Usage:
    python kinesis_producer.py --stream aws-progressive-labs-user-events \
        --region us-east-1 --records 100 --interval 0.1
"""

import argparse
import json
import random
import time
import uuid
from datetime import datetime, timezone

import boto3

EVENTS = ["page_view", "add_to_cart", "purchase", "search", "login", "logout"]
COUNTRIES = ["Ghana", "Nigeria", "Kenya", "Senegal", "Ethiopia", "South Africa"]


def generate_event():
    return {
        "event_id": str(uuid.uuid4()),
        "user_id": f"user_{random.randint(1000, 9999)}",
        "event_type": random.choice(EVENTS),
        "country": random.choice(COUNTRIES),
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "session_id": str(uuid.uuid4()),
        "value": round(random.uniform(0, 500), 2),
    }


def produce(stream_name: str, region: str, count: int, interval: float):
    client = boto3.client("kinesis", region_name=region)
    sent = 0

    print(f"Sending {count} records to stream '{stream_name}' ...")

    for i in range(count):
        event = generate_event()
        client.put_record(
            StreamName=stream_name,
            Data=json.dumps(event).encode("utf-8"),
            PartitionKey=event["user_id"],
        )
        sent += 1
        if sent % 10 == 0:
            print(f"  Sent {sent}/{count} records")
        time.sleep(interval)

    print(f"Done. Total records sent: {sent}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Kinesis producer")
    parser.add_argument("--stream", required=True, help="Kinesis stream name")
    parser.add_argument("--region", default="us-east-1")
    parser.add_argument("--records", type=int, default=50)
    parser.add_argument("--interval", type=float, default=0.1, help="Seconds between records")
    args = parser.parse_args()

    produce(args.stream, args.region, args.records, args.interval)
