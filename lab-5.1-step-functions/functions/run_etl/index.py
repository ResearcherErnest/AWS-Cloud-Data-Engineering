"""Trigger a Glue job and poll until completion."""

import os
import time

import boto3

glue = boto3.client("glue")


def handler(event, context):
    job_name = os.environ["GLUE_JOB_NAME"]

    run = glue.start_job_run(JobName=job_name)
    run_id = run["JobRunId"]

    while True:
        resp = glue.get_job_run(JobName=job_name, RunId=run_id)
        state = resp["JobRun"]["JobRunState"]

        if state in ("SUCCEEDED", "FAILED", "STOPPED", "TIMEOUT", "ERROR"):
            return {
                "status": state,
                "job_name": job_name,
                "run_id": run_id,
            }

        time.sleep(15)
