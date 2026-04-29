# Lab 5.1 — Step Functions Data Pipeline Orchestration

## Objectives

- Orchestrate a multi-step data pipeline with AWS Step Functions
- Use Lambda tasks for validation, ETL triggering, and notification
- Handle errors with Catch/Retry and fail gracefully
- Log all execution events to CloudWatch

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Operational Excellence** | Visual workflow; all transitions logged to CloudWatch |
| **Reliability** | Catch blocks on every task; explicit failure states |

## Architecture

```mermaid
stateDiagram-v2
    [*] --> ValidateInput
    ValidateInput --> ValidationPassed? : success
    ValidateInput --> ValidationFailed : error
    ValidationPassed? --> RunETL : valid=true
    ValidationPassed? --> ValidationFailed : valid=false
    RunETL --> ETLSucceeded? : success
    RunETL --> ETLFailed : error
    ETLSucceeded? --> NotifySuccess : SUCCEEDED
    ETLSucceeded? --> ETLFailed : other
    NotifySuccess --> [*]
    ValidationFailed --> PipelineFailed
    ETLFailed --> PipelineFailed
    PipelineFailed --> [*]
```

## Lambda Functions

| Function | Role |
|----------|------|
| `validate` | Lists S3 prefix; returns `valid=true/false` |
| `run_etl` | Starts Glue job; polls until SUCCEEDED/FAILED |
| `notify` | Logs status to CloudWatch (extend to SNS) |

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply

# Execute the pipeline
aws stepfunctions start-execution \
  --state-machine-arn $(terraform output -raw state_machine_arn) \
  --input '{"bucket":"data-lake-prod-<ACCOUNT_ID>","prefix":"raw/"}'

# Watch execution
aws stepfunctions list-executions \
  --state-machine-arn $(terraform output -raw state_machine_arn) \
  --query "executions[0].[status,name]"
```

## Teardown

```bash
terraform destroy -auto-approve
# Cost: $0.00 — Step Functions free tier covers 4000 state transitions/month
```
