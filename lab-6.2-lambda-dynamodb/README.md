# Lab 6.2 — Lambda + DynamoDB Real-Time Analytics

## Objectives

- Build a real-time event processing pipeline with Kinesis → Lambda → DynamoDB
- Expose a query API via API Gateway v2 (HTTP API)
- Use DynamoDB TTL, GSI, and point-in-time recovery
- Monitor with a CloudWatch dashboard

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Performance Efficiency** | PAY_PER_REQUEST DynamoDB; Lambda scales automatically |
| **Reliability** | DynamoDB PITR; Lambda retry via Kinesis event source |
| **Cost Optimization** | Serverless — no idle cost; TTL auto-expires old records |

## Architecture

```mermaid
flowchart LR
    PROD["Kinesis Producer\n(scripts from lab-2.3)"]
    KIN["Kinesis Stream\n1 shard"]
    LAM["Lambda\nanalytics-processor\npython3.12"]
    DDB["DynamoDB\nanalytics table\nGSI: event_type-index\nTTL: 7 days"]
    APIGW["API Gateway v2\nHTTP API"]
    CLIENT["HTTP Client\nGET /events?type=\nPOST /events"]

    PROD -->|put_record| KIN
    KIN -->|batch 100| LAM
    LAM -->|batch_writer| DDB
    APIGW -->|invoke| LAM
    CLIENT -->|REST| APIGW
```

## API Endpoints

| Method | Path | Description |
|--------|------|-------------|
| `GET` | `/events?type=page_view` | Query events by type via GSI |
| `POST` | `/events` | Ingest a single custom event |

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply

# Test POST
curl -X POST $(terraform output -raw api_endpoint) \
  -H "Content-Type: application/json" \
  -d '{"user_id":"u001","event_type":"purchase","country":"Ghana","value":99.99}'

# Test GET
curl "$(terraform output -raw api_endpoint)?type=purchase"

# Send Kinesis events
cd ../lab-2.3-kinesis
python scripts/kinesis_producer.py \
  --stream $(terraform -chdir=../lab-6.2-lambda-dynamodb output -raw kinesis_stream_name) \
  --records 20
```

## Teardown

```bash
terraform destroy -auto-approve
# Cost: $0.00 within free tier for lab volumes
```
