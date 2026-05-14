import argparse
import boto3
import json
import time
from datetime import datetime
import random

USER_IDS = ['user_001', 'user_002', 'user_003', 'user_004', 'user_005']

EVENTS = [
    'play', 'pause', 'resume', 'seek_forward', 'seek_backward',
    'stop', 'like', 'dislike', 'share'
]

CONTENT = [
    'Stranger Things',
    'The Crown',
    'Bridgerton',
    'The Witcher',
    'Black Mirror'
]


def generate_event():
    return {
        'timestamp': datetime.now().isoformat(),
        'user_id': random.choice(USER_IDS),
        'event_type': random.choice(EVENTS),
        'content': random.choice(CONTENT),
        'duration_seconds': random.randint(1, 3600),
        'device': random.choice(['web', 'mobile', 'tv']),
        'region': random.choice(['us-east', 'us-west', 'eu-west', 'ap-southeast'])
    }


def send_to_kinesis(kinesis_client, stream_name, event):
    try:
        kinesis_client.put_record(
            StreamName=stream_name,
            Data=json.dumps(event),
            PartitionKey=event['user_id']
        )
        return True
    except Exception as e:
        print(f"Error sending to Kinesis: {e}")
        return False


def main():
    parser = argparse.ArgumentParser(description='Kinesis event producer')
    parser.add_argument('--stream', default='aws-progressive-labs-user-events',
                        help='Kinesis stream name')
    parser.add_argument('--region', default='us-east-1',
                        help='AWS region')
    parser.add_argument('--records', type=int, default=0,
                        help='Number of records to send (0 = run indefinitely)')
    parser.add_argument('--interval', type=float, default=0.2,
                        help='Seconds between events (default: 0.2 = 5 events/sec)')
    args = parser.parse_args()

    kinesis = boto3.client('kinesis', region_name=args.region)

    print(f"Starting producer... Sending to stream: {args.stream}")
    print(f"Rate: {1/args.interval:.1f} events/sec | Records: {'unlimited' if args.records == 0 else args.records}")
    print("Press Ctrl+C to stop\n")

    event_count = 0
    start_time = time.time()

    try:
        while True:
            event = generate_event()

            if send_to_kinesis(kinesis, args.stream, event):
                event_count += 1

                if event_count % 10 == 0:
                    elapsed = time.time() - start_time
                    rate = event_count / elapsed
                    print(f"[{event_count}] Sent: {event['event_type']} "
                          f"by {event['user_id']} "
                          f"({rate:.1f} events/sec)")

            if args.records > 0 and event_count >= args.records:
                break

            time.sleep(args.interval)

    except KeyboardInterrupt:
        pass

    elapsed = time.time() - start_time
    print(f"\n\nStopped. Total events sent: {event_count}")
    print(f"Total time: {elapsed:.1f} seconds")
    print(f"Average rate: {event_count/elapsed:.1f} events/second")


if __name__ == '__main__':
    main()
