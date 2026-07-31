# Lab 5.2 — Apache Airflow on MWAA

> **CAUTION — most expensive lab in the repo.** Idle cost is **~$0.54/hr**
> (MWAA mw1.small $0.49 + NAT Gateway $0.045), or **~$390/month** if you forget
> it. MWAA bills from the moment the environment starts creating, not from when
> it becomes `AVAILABLE` — so the 25-minute provisioning wait is billable.
> Budget one contiguous session and run `terraform destroy` the moment you finish.

## Objectives

- Provision a managed Apache Airflow 2.9.2 environment on MWAA
- Deploy a 12-task DAG that orchestrates Glue Crawler + Glue ETL, then gates on data quality
- Understand MWAA's networking requirements (private subnets + NAT Gateway are mandatory)
- Manage DAGs as code, synced from S3 with a versioned `requirements.txt`

## Prerequisites

| Requirement | Notes |
|---|---|
| Terraform 1.5+ | `terraform -version` |
| AWS CLI v2, configured | `aws sts get-caller-identity` must succeed |
| `curl` + `jq` + `base64` | Needed to trigger the DAG from the CLI. On Windows use Git Bash. |
| MWAA-supported region | Defaults to `us-east-1`. Not all regions offer MWAA. |
| Python 3.9+ *(optional)* | Only to regenerate the sample data |

This lab is **self-contained** — it builds its own VPC, S3 buckets, Glue crawler
and Glue job. You do not need Labs 1.2, 1.3, 2.1 or 4.1 deployed first.

You do **not** need to set `aws_account_id`. It is resolved from your current
credentials via `data.aws_caller_identity.current`.

## AWS Well-Architected Pillars

| Pillar | Implementation | Deliberate lab deviation |
|--------|---------------|--------------------------|
| **Operational Excellence** | Managed Airflow removes scheduler/worker maintenance; DAGs versioned in S3; all five MWAA log groups enabled at INFO | — |
| **Reliability** | 2 retries with 5-min backoff on every task; MWAA spans two AZs; quality gate blocks downstream tasks on bad data | Single NAT Gateway in `us-east-1a` serves **both** private subnets. Production needs one NAT per AZ — this halves the cost but means an AZ-1a outage cuts egress for AZ-1b workers too. |
| **Security** | S3 Block Public Access on both buckets; MWAA bucket versioned; SSE-S3 on DAG objects; self-referencing-only security group ingress; MWAA inline policy scoped to this environment's ARN, its log groups, and Celery queues | The execution role also attaches four `*FullAccess` managed policies for lab convenience. **This is not least privilege** — see "Hardening" below. Webserver is `PUBLIC_ONLY` so you can reach the UI from a browser. |
| **Cost Optimization** | Smallest environment class (`mw1.small`), `max_workers = 2`, Glue job sized to 2 × G.1X, `force_destroy` on buckets so teardown never blocks | MWAA has no pause/stop — the only cost control is destroying it. |
| **Performance Efficiency** | Crawler and ETL run in parallel; five quality checks fan out concurrently | — |

## Architecture

```mermaid
flowchart TB
    subgraph VPC["VPC 10.0.0.0/16"]
        subgraph Pub["Public subnet (us-east-1a)"]
            NAT["NAT Gateway<br/>egress to PyPI"]
        end
        subgraph Private["Private subnets (us-east-1a / 1b)"]
            MWAA["MWAA mw1.small<br/>Airflow 2.9.2<br/>max_workers=2"]
        end
    end

    S3B["S3: mwaa bucket<br/>dags/ · requirements.txt · scripts/"]
    RAW["S3: data lake<br/>raw/"]
    PROC["S3: data lake<br/>processed/"]
    GLUE_C["Glue Crawler<br/>→ Data Catalog"]
    GLUE_J["Glue Job 4.0<br/>2 × G.1X PySpark"]

    S3B -->|DAG sync| MWAA
    MWAA --> NAT
    MWAA -->|triggers| GLUE_C
    MWAA -->|triggers| GLUE_J
    RAW --> GLUE_C
    RAW --> GLUE_J --> PROC
```

## DAG: `daily_data_pipeline`

Schedule `0 2 * * *`, `catchup=False`, 2 retries per task. **12 tasks:**

```
check_prerequisites
  → wait_for_new_data
    → crawl_raw_data ┐
    → run_pyspark_etl┘
      → validate_processed_output
        → quality_check_{row_count, null_values, duplicates, date_ranges, freshness}
          → update_metadata
            → log_execution_success
```

| Task | Operator | What it does |
|------|---------|--------------|
| `check_prerequisites` | PythonOperator | `head_bucket` on the data lake |
| `wait_for_new_data` | S3KeySensor | Polls `raw/*` every 60s, 1 hr timeout |
| `crawl_raw_data` | GlueCrawlerOperator | Catalogs `raw/` into `<project>-raw-db` |
| `run_pyspark_etl` | GlueJobOperator | Dedups `raw/` → writes `processed/` |
| `validate_processed_output` | PythonOperator | Fails the run if the ETL wrote nothing |
| `quality_check_row_count` | PythonOperator | Fails if `processed/` is empty |
| `quality_check_freshness` | PythonOperator | Fails if newest output is > 26 h old |
| `quality_check_null_values` | PythonOperator | **Stub** — always passes |
| `quality_check_duplicates` | PythonOperator | **Stub** — always passes |
| `quality_check_date_ranges` | PythonOperator | **Stub** — always passes |
| `update_metadata` | BashOperator | Stamps a UTC timestamp into the task log |
| `log_execution_success` | PythonOperator | Logs the run's execution date |

> Three quality checks are intentionally **unimplemented stubs** that print
> `PASS` without inspecting data. They exist to show the fan-out pattern. Filling
> them in with real assertions (e.g. via `awswrangler.s3.read_parquet`) is the
> recommended extension exercise — do not present them as working quality gates.

## Sample data

Terraform uploads `seed-data/sample_orders.parquet` to `raw/` automatically, so
the pipeline has valid input on the very first run. It is 12 rows with two
duplicate `id`s and one all-null row, so the ETL's dedup and null-drop logic has
something real to do — **expect 10 rows in `processed/`**.

To use your own data, drop Parquet files into `raw/`:

```bash
aws s3 cp ./my-data.parquet "s3://$(terraform output -raw datalake_bucket_name)/raw/"
```

Regenerate the sample instead with `python scripts/generate_seed_data.py`.

> The seed file must be **valid Parquet**. A zero-byte placeholder satisfies the
> S3KeySensor but makes `spark.read.parquet()` fail on the footer read, killing
> the DAG at `run_pyspark_etl`.

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars   # optional — defaults work

terraform init
terraform validate
terraform plan      # free — read this before applying
terraform apply
```

**MWAA takes 20–30 minutes to reach `AVAILABLE`.** Watch it:

```bash
watch -n 60 'aws mwaa get-environment \
  --name $(terraform output -raw mwaa_environment_name) \
  --query "Environment.Status" --output text'
```

Open the UI (the output has no scheme, so prepend `https://`):

```bash
echo "https://$(terraform output -raw mwaa_webserver_url)"
```

### Trigger the DAG from the CLI

`aws mwaa create-cli-token` only mints a token — it does not run anything. You
must POST the token to the environment's CLI endpoint:

```bash
ENV=$(terraform output -raw mwaa_environment_name)
TOKEN=$(aws mwaa create-cli-token --name "$ENV" --query CliToken --output text)
HOST=$(aws mwaa create-cli-token --name "$ENV" --query WebServerHostname --output text)

curl -s -X POST "https://$HOST/aws_mwaa/cli" \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: text/plain" \
  --data-raw "dags trigger daily_data_pipeline" \
  | jq -r '.stdout' | base64 --decode
```

CLI tokens expire after 60 seconds — re-mint for each command. Swap the
`--data-raw` payload for `dags list` or `dags state daily_data_pipeline <date>`.

## Verification

You have completed the lab when all of the following hold:

1. `aws mwaa get-environment` reports `Status: AVAILABLE`
2. `daily_data_pipeline` appears in the Airflow UI with **no import errors**
3. A triggered run shows **12 green tasks** in Graph view
4. `processed/` contains Parquet output with the duplicates removed:
   ```bash
   aws s3 ls "s3://$(terraform output -raw datalake_bucket_name)/processed/"
   ```
5. The Glue Data Catalog has a table under `<project>-raw-db`:
   ```bash
   aws glue get-tables --database-name "$(terraform output -raw glue_crawler_name | sed 's/-raw-crawler/-raw-db/')" \
     --query 'TableList[].Name'
   ```

Screenshot the Graph view before you destroy — it is the artifact worth keeping.

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| Environment stuck `CREATING` > 40 min, then `CREATE_FAILED` | Almost always `requirements.txt` failing to install | Read the **Scheduler** log group, stream prefix `requirements_install_` (below) |
| DAG missing from the UI | Import error, or `dags/` not synced | Check the **DAGProcessing** log group |
| DAG import timeout | The DAG calls STS at parse time, and the processor re-parses every ~30s | Replace the `boto3.client("sts")` call in `data_pipeline_dag.py` with an Airflow Variable |
| `run_pyspark_etl` fails immediately | `raw/` holds no valid Parquet | See "Sample data" above |
| `wait_for_new_data` hangs the whole hour | Nothing matching `raw/*` | Upload a file, or set `mode="reschedule"` so it frees its worker slot |
| Tasks queue but never run | `mw1.small` with `max_workers = 2`, and a poke-mode sensor is holding a slot | Wait, or switch the sensor to `reschedule` mode |

```bash
# The #1 MWAA failure: requirements installation
aws logs tail "airflow-$(terraform output -raw mwaa_environment_name)-Scheduler" \
  --log-stream-name-prefix requirements_install_ --since 1h
```

MWAA installs `requirements.txt` into a network-isolated worker, which is why
the NAT Gateway is **not optional**. The pinned constraints URL must match your
Airflow version and its Python runtime — 2.9.2 runs Python 3.11, hence
`constraints-3.11.txt`.

## Teardown

```bash
terraform destroy -auto-approve
```

MWAA deletion takes 10–15 minutes. **Verify nothing is still billing:**

```bash
aws mwaa list-environments --query 'Environments'          # should be []
aws ec2 describe-nat-gateways \
  --filter 'Name=state,Values=available' --query 'NatGateways[].NatGatewayId'
aws ec2 describe-addresses --query 'Addresses[?AssociationId==null].AllocationId'
```

An Elastic IP that is allocated but **not** associated still bills (~$0.005/hr).
Release any allocation IDs the third command returns.

## Hardening (extension exercises)

Each of these is a genuine production gap left in place for lab simplicity:

1. **Least privilege** — replace `AmazonS3FullAccess`, `AWSGlueConsoleFullAccess`,
   `CloudWatchFullAccess` and `AWSStepFunctionsFullAccess` on the MWAA execution
   role with policies scoped to these two buckets and this crawler/job. The
   highest-value change in this lab.
2. **Private webserver** — set `webserver_access_mode = "PRIVATE_ONLY"` and reach
   the UI through a VPC interface endpoint.
3. **Sensor efficiency** — `mode="reschedule"` or the deferrable `S3KeySensor`.
4. **No network calls at parse time** — move the STS lookup out of module scope.
5. **Real quality checks** — implement the three stubs.
6. **`logical_date`** — `context["execution_date"]` is deprecated in 2.9 and gone in Airflow 3.
7. **Cost guardrail** — add an AWS Budgets alarm before the first `apply`.
