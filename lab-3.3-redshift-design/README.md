# Lab 3.3 — Table Design: DistKey, SortKey, and Compression

## Objectives

- Understand Redshift distribution styles and when to use each
- Apply compound and interleaved sort keys
- Use column-level compression encodings to reduce storage
- Compare query plans and execution times across design choices

## AWS Well-Architected Pillars

| Pillar | Implementation |
|--------|---------------|
| **Performance Efficiency** | DistKey co-locates joins; SortKey enables zone-map pruning |
| **Cost Optimization** | Compression reduces storage and scan I/O, lowering query cost |

## Architecture

```mermaid
flowchart LR
    subgraph Redshift["Redshift datawarehouse"]
        E["orders_even\nDISTSTYLE EVEN\nSORTKEY order_date"]
        K["orders_distkey\nDISTKEY customer_id\nSORTKEY order_date, region"]
        A["orders_auto\nDISTSTYLE AUTO\nSORTKEY AUTO"]
        D["dim_region\nDISTSTYLE ALL\nsmall dimension"]
        C["orders_compressed\nColumn-level encodings\nDELTA, LZO, BYTEDICT"]
    end
    QUERY["Analyst Query\nJoin fact + dim"] --> K
    QUERY --> D
```

## Distribution Style Decision Guide

| Style | When to use |
|-------|------------|
| `EVEN` | No clear join key; uniform distribution |
| `KEY (distkey)` | Frequent joins on a high-cardinality column |
| `ALL` | Small dimension table (< few million rows) |
| `AUTO` | Let Redshift choose (recommended for new schemas) |

## Quick Start

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply

# Connect and run table design scripts
psql -h $(terraform output -raw redshift_endpoint | cut -d: -f1) \
     -p 5439 -U admin -d datawarehouse \
     -f sql/table_design.sql
```

## Key SQL Files

| File | Purpose |
|------|---------|
| `sql/table_design.sql` | Create tables with different distribution and sort strategies; SVV diagnostic queries |

## Teardown

```bash
terraform destroy -auto-approve
# Cost: $0.25/hr — destroy immediately after lab
```
