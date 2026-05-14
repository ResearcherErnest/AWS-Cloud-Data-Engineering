import argparse
import boto3
import json
import time
from datetime import datetime


class KinesisConsumer:
    def __init__(self, stream_name, region, iterator_type):
        self.stream_name = stream_name
        self.kinesis = boto3.client('kinesis', region_name=region)
        self.shard_iterators = {}
        self.event_counts = {}
        self.last_event_time = time.time()
        self.iterator_type = iterator_type
        self.initialize_shards()

    def initialize_shards(self):
        response = self.kinesis.describe_stream(StreamName=self.stream_name)
        shards = response['StreamDescription']['Shards']

        print(f"Found {len(shards)} shards:")
        for shard in shards:
            shard_id = shard['ShardId']
            iterator_response = self.kinesis.get_shard_iterator(
                StreamName=self.stream_name,
                ShardId=shard_id,
                ShardIteratorType=self.iterator_type
            )
            self.shard_iterators[shard_id] = iterator_response['ShardIterator']
            self.event_counts[shard_id] = 0
            print(f"  - {shard_id}")
        print()

    def process_event(self, event_data):
        try:
            event = json.loads(event_data)
            user_id = event.get('user_id', 'unknown')
            if user_id not in self.event_counts:
                self.event_counts[user_id] = 0
            self.event_counts[user_id] += 1
            return event
        except json.JSONDecodeError:
            return None

    def consume(self, duration):
        print(f"Starting consumer... Reading from: {self.stream_name}")
        print(f"Duration: {'unlimited' if duration == 0 else f'{duration}s'} | Iterator: {self.iterator_type}")
        print("Press Ctrl+C to stop\n")

        total_events = 0
        start_time = time.time()

        try:
            while True:
                if duration > 0 and (time.time() - start_time) >= duration:
                    break

                for shard_id, iterator in list(self.shard_iterators.items()):
                    if not iterator:
                        continue

                    try:
                        response = self.kinesis.get_records(
                            ShardIterator=iterator,
                            Limit=100
                        )
                        self.shard_iterators[shard_id] = response['NextShardIterator']

                        for record in response['Records']:
                            event = self.process_event(record['Data'])
                            if event:
                                total_events += 1

                                if total_events % 20 == 0:
                                    print(f"\n[{total_events}] Events Processed")
                                    print(f"Event type: {event['event_type']}")
                                    print(f"User: {event['user_id']}")
                                    print(f"Content: {event['content']}")
                                    print(f"Device: {event['device']}")
                                    print("-" * 50)

                    except Exception as e:
                        print(f"Error reading from {shard_id}: {e}")

                time.sleep(1)

        except KeyboardInterrupt:
            pass

        print(f"\n\nStopped. Total events processed: {total_events}")
        print("\nEvents by user:")
        for user_id, count in self.event_counts.items():
            if count > 0:
                print(f"  {user_id}: {count} events")


def main():
    parser = argparse.ArgumentParser(description='Kinesis event consumer')
    parser.add_argument('--stream', default='aws-progressive-labs-user-events',
                        help='Kinesis stream name')
    parser.add_argument('--region', default='us-east-1',
                        help='AWS region')
    parser.add_argument('--iterator', default='LATEST',
                        choices=['LATEST', 'TRIM_HORIZON'],
                        help='Shard iterator type (default: LATEST)')
    parser.add_argument('--duration', type=int, default=0,
                        help='How long to run in seconds (0 = run indefinitely)')
    args = parser.parse_args()

    consumer = KinesisConsumer(args.stream, args.region, args.iterator)
    consumer.consume(args.duration)


if __name__ == '__main__':
    main()
