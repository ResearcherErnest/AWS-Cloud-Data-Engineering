# Lab 4.2: Schema Evolution and Versioning

## Objectives

- Register a schema in AWS Glue Schema Registry with BACKWARD compatibility
- Evolve the schema across 3 versions by adding optional fields
- Validate that older data is still readable after schema changes
- Use a Glue job to read multi-version data and combine it into a single dataset

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Operational Excellence** | Schema Registry enforces the contract between producers and consumers |
| **Reliability** | BACKWARD compatibility ensures existing consumers keep working when producers add optional columns |

## Architecture

```
CustomerSchema (Glue Registry — BACKWARD compatible)
├── Version 1.0 — customer_id, email, signup_date, country (required)
├── Version 2.0 — + phone (optional)               ← BACKWARD compatible
└── Version 3.0 — + subscription_tier (optional)   ← BACKWARD compatible

S3 Data Sources
├── schemas/v1.0/customers_v1.json  (3 records)
├── schemas/v2.0/customers_v2.json  (3 records + phone)
└── schemas/v3.0/customers_v3.json  (3 records + phone + subscription_tier)
        ↓
Glue Job: CustomerSchemaValidation
        ↓
Reads each version, prints counts, combines → 9 total records
SCHEMA COMPATIBILITY VERIFIED ✓
```

## Schema Compatibility Modes

| Mode | Meaning |
|------|---------|
| `BACKWARD` | New schema can read data written by old schema: safe to add optional fields |
| `FORWARD` | Old schema can read data written by new schema |
| `FULL` | Both BACKWARD and FORWARD |
| `NONE` | No compatibility check enforced |

## Quick Start

```bash
# 1. Set your account ID
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars and set aws_account_id

# 2. Deploy infrastructure (registry, v1 schema, S3 data, Glue job)
terraform init && terraform apply

# 3. Register schema v2.0 and v3.0 via AWS Console (see Part 5 below)

# 4. Run the validation job
aws glue start-job-run --job-name $(terraform output -raw glue_job_name)
```

## Part 5: Register Schema Versions (AWS Console)

Terraform creates the registry and v1.0 schema. Versions 2.0 and 3.0 are
registered manually to simulate real-world schema evolution over time.

### Step 5.1: Open Schema Registry
AWS Console → Glue → Schema Registry → Schemas → **CustomerSchema**

### Step 5.2: Register v2.0 (adds optional phone field)
1. Click **Register version**
2. Paste the schema below
3. Description: `Added optional phone field for customer contact (backwards compatible)`
4. Click **Register version**

```json
{
  "type": "record",
  "name": "Customer",
  "namespace": "com.company.data",
  "fields": [
    {"name": "customer_id", "type": "string", "doc": "Unique customer identifier"},
    {"name": "email",       "type": "string", "doc": "Customer email address"},
    {"name": "signup_date", "type": "string", "doc": "Date customer signed up (ISO 8601 format)"},
    {"name": "country",     "type": "string", "doc": "Customer country (ISO 3166-1 alpha-2 code)"},
    {"name": "phone",       "type": ["null", "string"], "default": null,
     "doc": "Customer phone number (optional, added v2.0)"}
  ]
}
```

### Step 5.3: Register v3.0 (adds optional subscription_tier field)
1. Click **Register version**
2. Paste the schema below
3. Description: `Added subscription_tier field for monetization (backwards compatible)`
4. Click **Register version**

```json
{
  "type": "record",
  "name": "Customer",
  "namespace": "com.company.data",
  "fields": [
    {"name": "customer_id",       "type": "string"},
    {"name": "email",             "type": "string"},
    {"name": "signup_date",       "type": "string"},
    {"name": "country",           "type": "string"},
    {"name": "phone",             "type": ["null", "string"], "default": null},
    {"name": "subscription_tier", "type": ["null", "string"], "default": "free",
     "doc": "Subscription level: free, pro, enterprise (optional, added v3.0)"}
  ]
}
```

### Step 5.4: Verify Version History
In the Schema Registry console you should see 3 versions with COMPATIBLE status.

## Expected Job Output

```
[TEST 1] Reading v1.0 data (no phone field)...
Successfully read 3 v1.0 records
Missing optional 'phone' field handled correctly

[TEST 2] Reading v2.0 data (with phone field)...
Successfully read 3 v2.0 records
New optional 'phone' field handled correctly

[TEST 3] Reading v3.0 data (with phone and subscription_tier)...
Successfully read 3 v3.0 records
Multiple new optional fields handled correctly

[COMBINING] Merging all schema versions...
Combined total: 9 records
Proof: schemas can coexist and be merged!

SCHEMA COMPATIBILITY VERIFIED
```

## Teardown

> **Important:** Do NOT delete `CustomerSchema` from the Glue Schema Registry:
> it is required for **Lab 4.3**. Only delete the Glue job and S3 data.

```bash
# Delete the Glue job and S3 data uploads
terraform destroy -auto-approve

# The schema registry and CustomerSchema are intentionally kept for Lab 4.3.
# To fully clean up after Lab 4.3 is complete, delete via console:
# Glue → Schema Registry → CustomerSchema → Delete
```
