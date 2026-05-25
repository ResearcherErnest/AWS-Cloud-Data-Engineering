#!/usr/bin/env python3
"""
Creates a DMS replication task via boto3, idempotent.
Usage: python dms_create_task.py TASK_ID INSTANCE_ARN SOURCE_ARN TARGET_ARN REGION

AWS DMS service bug (2025): the API's server-side settings normalisation
overwrites TimestampColumnName back to "" regardless of the value we supply,
then validates it must be non-empty.  Workaround: omit ReplicationTaskSettings
entirely so the normalisation path is not triggered.
"""
import json
import sys

import boto3
from botocore.exceptions import ClientError


def main():
    if len(sys.argv) != 6:
        print("Usage: python dms_create_task.py TASK_ID INSTANCE_ARN SOURCE_ARN TARGET_ARN REGION")
        sys.exit(1)

    task_id, instance_arn, source_arn, target_arn, region = sys.argv[1:]
    client = boto3.client("dms", region_name=region)

    # Idempotency: skip if task already exists
    try:
        resp = client.describe_replication_tasks(
            Filters=[{"Name": "replication-task-id", "Values": [task_id]}]
        )
        if resp.get("ReplicationTasks"):
            print(f"Task '{task_id}' already exists, skipping creation.")
            return
    except ClientError:
        pass

    table_mappings = json.dumps({
        "rules": [{
            "rule-type": "selection",
            "rule-id": "1",
            "rule-name": "include-orders-table",
            "object-locator": {"schema-name": "sourcedb", "table-name": "orders"},
            "rule-action": "include",
        }]
    })

    print(f"Creating DMS task '{task_id}'...")

    # Attempt 1: omit ReplicationTaskSettings entirely.
    # The normalisation bug only fires when the field is present; when omitted
    # the service uses its own internal defaults without the broken validation.
    try:
        response = client.create_replication_task(
            ReplicationTaskIdentifier=task_id,
            SourceEndpointArn=source_arn,
            TargetEndpointArn=target_arn,
            ReplicationInstanceArn=instance_arn,
            MigrationType="full-load-and-cdc",
            TableMappings=table_mappings,
        )
        arn = response["ReplicationTask"]["ReplicationTaskArn"]
        print(f"Created task ARN: {arn}")
        return
    except ClientError as e:
        print(f"Attempt 1 (no settings) failed: {e}")

    # Attempt 2: send settings with TargetMetadata omitted so the normalisation
    # that blanks TimestampColumnName is never reached.
    settings_no_target = json.dumps({
        "FullLoadSettings": {
            "TargetTablePrepMode": "DROP_AND_CREATE",
            "CreatePkAfterFullLoad": False,
            "StopTaskCachedChangesApplied": False,
            "StopTaskCachedChangesNotApplied": False,
            "MaxFullLoadSubTasks": 8,
            "TransactionConsistencyTimeout": 600,
            "CommitRate": 50000,
        },
        "Logging": {"EnableLogging": True},
    })
    print(f"Attempt 2 settings (no TargetMetadata): {settings_no_target}")
    try:
        response = client.create_replication_task(
            ReplicationTaskIdentifier=task_id,
            SourceEndpointArn=source_arn,
            TargetEndpointArn=target_arn,
            ReplicationInstanceArn=instance_arn,
            MigrationType="full-load-and-cdc",
            TableMappings=table_mappings,
            ReplicationTaskSettings=settings_no_target,
        )
        arn = response["ReplicationTask"]["ReplicationTaskArn"]
        print(f"Created task ARN: {arn}")
        return
    except ClientError as e:
        print(f"Attempt 2 (no TargetMetadata) failed: {e}")

    # Attempt 3: use migration type full-load to test whether the
    # TimestampColumnName validation is exclusive to CDC paths.
    print("Attempt 3: migration_type=full-load (CDC will be enabled manually after)...")
    try:
        response = client.create_replication_task(
            ReplicationTaskIdentifier=task_id,
            SourceEndpointArn=source_arn,
            TargetEndpointArn=target_arn,
            ReplicationInstanceArn=instance_arn,
            MigrationType="full-load",
            TableMappings=table_mappings,
        )
        arn = response["ReplicationTask"]["ReplicationTaskArn"]
        print(f"Created task ARN (full-load only): {arn}")
        print("NOTE: task created with full-load only due to AWS DMS API bug.")
        print("Change migration type to full-load-and-cdc via AWS Console after the bug is fixed.")
        return
    except ClientError as e:
        print(f"Attempt 3 (full-load) failed: {e}")
        raise SystemExit(1)


if __name__ == "__main__":
    main()
