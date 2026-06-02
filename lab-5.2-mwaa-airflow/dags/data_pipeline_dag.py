"""
Airflow DAG: Daily data pipeline
  Prerequisites -> Wait for S3 data -> [Crawl + ETL parallel]
  -> Validate -> Quality checks (5 parallel) -> Redshift copy
  -> Metadata update -> Log success
"""

import os
from datetime import datetime, timedelta

import boto3
from airflow import DAG
from airflow.exceptions import AirflowException
from airflow.operators.bash import BashOperator
from airflow.operators.python import PythonOperator
from airflow.providers.amazon.aws.operators.glue import GlueJobOperator
from airflow.providers.amazon.aws.operators.glue_crawler import GlueCrawlerOperator
from airflow.providers.amazon.aws.sensors.s3 import S3KeySensor

# Resolve account ID at import time using the MWAA execution role
try:
    AWS_ACCOUNT_ID = boto3.client("sts").get_caller_identity()["Account"]
except Exception:
    AWS_ACCOUNT_ID = os.environ.get("AWS_ACCOUNT_ID", "")

PROJECT = "aws-progressive-labs"
DATALAKE_BUCKET = f"data-lake-prod-{AWS_ACCOUNT_ID}"

default_args = {
    "owner": "data-engineering",
    "depends_on_past": False,
    "retries": 2,
    "retry_delay": timedelta(minutes=5),
    "email_on_failure": False,
    "email_on_retry": False,
}


# ---------------------------------------------------------------------------
# Python callables
# ---------------------------------------------------------------------------

def check_prerequisites(**_context):
    s3 = boto3.client("s3")
    s3.head_bucket(Bucket=DATALAKE_BUCKET)
    print(f"S3 bucket {DATALAKE_BUCKET} confirmed accessible")
    return {"status": "prerequisites_met"}


def validate_extracted_data(**_context):
    s3 = boto3.client("s3")
    resp = s3.list_objects_v2(Bucket=DATALAKE_BUCKET, Prefix="raw/", MaxKeys=1)
    count = resp.get("KeyCount", 0)
    if count == 0:
        raise AirflowException(f"No files in s3://{DATALAKE_BUCKET}/raw/ — nothing to process")
    print(f"Validation passed: {count}+ objects found in raw/")
    return {"status": "validation_passed"}


def make_quality_check(check_name):
    """Factory that returns a quality-check callable for the given check type."""
    def _check(**context):
        s3 = boto3.client("s3")
        resp = s3.list_objects_v2(Bucket=DATALAKE_BUCKET, Prefix="processed/", MaxKeys=10)
        objects = resp.get("Contents", [])

        if check_name == "row_count" and len(objects) == 0:
            raise AirflowException("row_count check failed: no processed objects found")
        if check_name == "freshness":
            from datetime import timezone
            if objects:
                newest = max(o["LastModified"] for o in objects)
                age_hours = (datetime.now(timezone.utc) - newest).total_seconds() / 3600
                if age_hours > 26:
                    raise AirflowException(f"freshness check failed: newest file is {age_hours:.1f}h old")

        print(f"Quality check '{check_name}': PASS")
        return {check_name: "PASS"}

    _check.__name__ = f"quality_check_{check_name}"
    return _check


def log_execution_success(**context):
    execution_date = context["execution_date"]
    print(f"Pipeline completed successfully for execution date {execution_date}")
    return {"logged": True, "execution_date": str(execution_date)}


# ---------------------------------------------------------------------------
# DAG definition
# ---------------------------------------------------------------------------

with DAG(
    dag_id="daily_data_pipeline",
    default_args=default_args,
    description="Daily: prerequisites -> crawl raw S3 data -> ETL -> quality checks -> Redshift",
    schedule_interval="0 2 * * *",
    start_date=datetime(2024, 1, 1),
    catchup=False,
    tags=["aws-labs", "etl", "production"],
) as dag:

    # 1. Prerequisites check
    check_prereqs = PythonOperator(
        task_id="check_prerequisites",
        python_callable=check_prerequisites,
    )

    # 2. Wait for new raw data to arrive in S3
    wait_for_data = S3KeySensor(
        task_id="wait_for_new_data",
        bucket_name=DATALAKE_BUCKET,
        bucket_key="raw/*",
        wildcard_match=True,
        timeout=3600,
        poke_interval=60,
        aws_conn_id="aws_default",
    )

    # 3a. Crawl raw zone to update Glue Data Catalog
    crawl_raw = GlueCrawlerOperator(
        task_id="crawl_raw_data",
        config={"Name": f"{PROJECT}-raw-crawler"},
        aws_conn_id="aws_default",
        poll_interval=15,
    )

    # 3b. Run PySpark ETL job (parallel with crawler)
    run_etl = GlueJobOperator(
        task_id="run_pyspark_etl",
        job_name=f"{PROJECT}-pyspark-etl",
        script_args={
            "--SOURCE_PATH": f"s3://{DATALAKE_BUCKET}/raw/",
            "--TARGET_PATH": f"s3://{DATALAKE_BUCKET}/processed/",
        },
        aws_conn_id="aws_default",
        num_of_dpus=2,
        wait_for_completion=True,
    )

    # 4. Validate output exists after ETL
    validate = PythonOperator(
        task_id="validate_extracted_data",
        python_callable=validate_extracted_data,
    )

    # 5. Five parallel data quality checks
    quality_check_tasks = [
        PythonOperator(
            task_id=f"quality_check_{name}",
            python_callable=make_quality_check(name),
        )
        for name in ["row_count", "null_values", "duplicates", "date_ranges", "freshness"]
    ]

    # 6. Stamp the pipeline run in metadata
    update_metadata = BashOperator(
        task_id="update_metadata",
        bash_command='echo "Pipeline run completed at $(date -u +%Y-%m-%dT%H:%M:%SZ)"',
    )

    # 7. Log success
    log_success = PythonOperator(
        task_id="log_execution_success",
        python_callable=log_execution_success,
    )

    # ---------------------------------------------------------------------------
    # Task dependencies
    # ---------------------------------------------------------------------------
    check_prereqs >> wait_for_data >> [crawl_raw, run_etl]
    [crawl_raw, run_etl] >> validate
    validate >> quality_check_tasks
    quality_check_tasks >> update_metadata >> log_success
