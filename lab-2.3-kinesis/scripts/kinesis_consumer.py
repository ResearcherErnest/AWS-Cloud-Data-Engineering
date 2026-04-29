"""
Kinesis Data Stream consumer — reads and prints records from all shards.

Usage:
    python kinesis_consumer.py --stream aws-progressive-labs-user-events \
        --region us-east-1 --iterator TRIM_HORIZON
"""

import argparse
import base64
import json
import time

import boto3


def consume(stream_name: str, region: str, iterator_type: str, duration: int):
    client = boto3.client("kinesis", region_name=region)

    response = client.describe_stream_summary(StreamName=stream_name)
    shard_count = response["StreamDescriptionSummary"]["OpenShardCount"]
    print(f"Stream '{stream_name}' has {shard_count} shard(s). Reading with {iterator_type} ...")

    # Get shard iterators for all shards
    shards = client.list_shards(StreamName=stream_name)["Shards"]
    iterators = {}
    for shard in shards:
        shard_id = shard["ShardId"]
        resp = client.get_shard_iterator(
            StreamName=stream_name,
            ShardId=shard_id,
            ShardIteratorType=iterator_type,
        )
        iterators[shard_id] = resp["ShardIterator"]

    total_read = 0
    start = time.time()

    while time.time() - start < duration:
        for shard_id, it in list(iterators.items()):
            if it is None:
                continue
            response = client.get_records(ShardIterator=it, Limit=100)
            iterators[shard_id] = response.get("NextShardIterator")

            for record in response["Records"]:
                data = json.loads(record["Data"].decode("utf-8"))
                print(f"[{shard_id}] {data.get('event_type')} | user={data.get('user_id')} | "
                      f"country={data.get('country')} | ts={data.get('timestamp')}")
                total_read += 1

        time.sleep(1)

    print(f"\nTotal records consumed: {total_read}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Kinesis consumer")
    parser.add_argument("--stream", required=True, help="Kinesis stream name")
    parser.add_argument("--region", default="us-east-1")
    parser.add_argument("--iterator", default="LATEST",
                        choices=["TRIM_HORIZON", "LATEST", "AT_SEQUENCE_NUMBER"])
    parser.add_argument("--duration", type=int, default=30, help="Seconds to read before stopping")
    args = parser.parse_args()

    consume(args.stream, args.region, args.iterator, args.duration)
