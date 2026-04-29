# Lab 4.2 — Schema Evolution and Versioning

## Objectives

- Register a schema in the AWS Glue Schema Registry with BACKWARD compatibility
- Handle added/removed columns gracefully using Glue DynamicFrames
- Use `unionByName(allowMissingColumns=True)` to merge data across schema versions

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Operational Excellence** | Schema Registry enforces contract between producers and consumers |
| **Reliability** | BACKWARD compatibility ensures existing consumers keep working when producers add columns |

## Architecture

```mermaid
flowchart LR
    V1["Data v1\nevent_id, user_id\nevent_type, timestamp"]
    V2["Data v2\n+ country, value\n(new columns)"]
    GLUE["Glue Job\nDynamicFrame union\nResolveChoice + DropNullFields"]
    REG["Glue Schema Registry\nBACKWARD compatible\nAvro schema"]
    OUT["S3 processed/\nschema-evolution/\nParquet partitioned\nby event_type"]

    V1 --> GLUE
    V2 --> GLUE
    REG -->|validates| GLUE
    GLUE --> OUT
```

## Schema Compatibility Modes

| Mode | Meaning |
|------|---------|
| `BACKWARD` | New schema can read data written by old schema (add optional fields) |
| `FORWARD` | Old schema can read data written by new schema |
| `FULL` | Both BACKWARD and FORWARD |
| `NONE` | No compatibility check |

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply

aws glue start-job-run --job-name $(terraform output -raw glue_job_name)
```

## Teardown

```bash
terraform destroy -auto-approve
```
