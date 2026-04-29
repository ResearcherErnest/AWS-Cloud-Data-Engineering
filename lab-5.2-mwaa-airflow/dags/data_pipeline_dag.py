"""
Airflow DAG: Daily data pipeline
  Crawl raw data -> Run Glue ETL -> Verify output -> Notify
"""

from datetime import datetime, timedelta

from airflow import DAG
from airflow.operators.python import PythonOperator
from airflow.providers.amazon.aws.operators.glue import GlueJobOperator
from airflow.providers.amazon.aws.operators.glue_crawler import GlueCrawlerOperator
from airflow.providers.amazon.aws.sensors.glue import GlueJobSensor

default_args = {
    "owner": "data-engineering",
    "retries": 2,
    "retry_delay": timedelta(minutes=5),
    "email_on_failure": False,
    "email_on_retry": False,
}

PROJECT = "aws-progressive-labs"

with DAG(
    dag_id="daily_data_pipeline",
    default_args=default_args,
    description="Daily: crawl raw S3 data, run ETL, verify processed output",
    schedule_interval="@daily",
    start_date=datetime(2024, 1, 1),
    catchup=False,
    tags=["aws-labs", "etl", "production"],
) as dag:

    crawl_raw = GlueCrawlerOperator(
        task_id="crawl_raw_data",
        config={"Name": f"{PROJECT}-raw-crawler"},
        aws_conn_id="aws_default",
        poll_interval=15,
    )

    run_etl = GlueJobOperator(
        task_id="run_pyspark_etl",
        job_name=f"{PROJECT}-pyspark-etl",
        script_args={
            "--SOURCE_PATH": f"s3://data-lake-prod/raw/",
            "--TARGET_PATH": f"s3://data-lake-prod/processed/",
        },
        aws_conn_id="aws_default",
        num_of_dpus=2,
        wait_for_completion=True,
    )

    def verify_output(**context):
        import boto3
        s3 = boto3.client("s3")
        resp = s3.list_objects_v2(Bucket="data-lake-prod", Prefix="processed/", MaxKeys=1)
        count = resp.get("KeyCount", 0)
        if count == 0:
            raise ValueError("No files found in processed/ — ETL may have failed")
        print(f"Verification passed: {count}+ objects in processed/")

    verify = PythonOperator(
        task_id="verify_processed_output",
        python_callable=verify_output,
    )

    crawl_raw >> run_etl >> verify
