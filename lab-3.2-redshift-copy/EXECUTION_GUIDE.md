# Lab 3.2 — Execution & Manual Verification Guide

## Prerequisites

| Tool | Check | Required |
|------|-------|---------|
| Terraform | `terraform -v` | >= 1.5 |
| AWS CLI | `aws --version` | >= 2.x |
| Python | `python --version` | >= 3.9 |
| psql | `psql --version` | any |
| AWS credentials | `aws sts get-caller-identity` | must return account + ARN |

```bash
cd lab-3.2-redshift-copy
pip install -r requirements.txt
```

---

## Phase 1 — Generate Sample Data

```bash
# Default: 3,000 customers / 50,000 orders / 1,000,000 events
python generate_data.py

# Smaller run for quick testing
python generate_data.py --customers 500 --orders 5000 --events 100000
```

Output layout (mirrors S3 prefix structure):
```
data/
  customers/customers.csv   — 3,000 rows
  orders/orders.csv         — 50,000 rows
  events/events.csv         — 1,000,000 rows
```

**Verify locally:**
```bash
python -c "
import csv
for p in ['data/customers/customers.csv','data/orders/orders.csv','data/events/events.csv']:
    with open(p) as f: rows = list(csv.reader(f))
    print(f'{p}: {len(rows)-1:,} rows | header: {rows[0]}')
"
```

Expected headers:
- customers: `customer_id, customer_name, country, signup_date, lifetime_value`
- orders:    `order_id, customer_id, product, amount, order_date`
- events:    `event_id, user_id, event_type, event_timestamp, session_id, duration_seconds`

---

## Phase 2 — Provision Infrastructure (Terraform)

```bash
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars` — two values are required:
```hcl
aws_account_id           = "123456789012"   # your 12-digit account ID
redshift_master_password = "MyPass123!"     # min 8 chars, upper+lower+digit
```

```bash
terraform init
terraform plan          # review resources before creating
terraform apply         # type 'yes' to confirm
```

What Terraform creates:
- VPC with 1 public + 2 private subnets and a NAT gateway
- Security groups (port 5439 restricted to private compute layer)
- IAM role for Redshift with S3 read and Glue access
- `dc2.large` Redshift cluster (encrypted, private, SSL enforced, enhanced VPC routing)
- Glue catalog database for Spectrum

Capture outputs — you need these in later phases:
```bash
terraform output
```
```
redshift_endpoint      = "xxxx.us-east-1.redshift.amazonaws.com:5439"
redshift_cluster_id    = "aws-progressive-labs-dw-32"
spectrum_glue_database = "aws-progressive-labs_spectrum"
redshift_iam_role_arn  = "arn:aws:iam::123456789012:role/aws-progressive-labs-redshift-role"
```

**Verify cluster is ready:**
```bash
aws redshift describe-clusters \
  --cluster-identifier $(terraform output -raw redshift_cluster_id) \
  --query 'Clusters[0].ClusterStatus' --output text
# Expected: available
```

---

## Phase 3 — Upload CSVs to S3

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
BUCKET="data-lake-prod-${ACCOUNT_ID}"

aws s3 sync data/customers/ s3://${BUCKET}/raw/customers/
aws s3 sync data/orders/    s3://${BUCKET}/raw/orders/
aws s3 sync data/events/    s3://${BUCKET}/raw/events/
```

**Verify S3 upload:**
```bash
aws s3 ls s3://${BUCKET}/raw/customers/
aws s3 ls s3://${BUCKET}/raw/orders/
aws s3 ls s3://${BUCKET}/raw/events/
# Each line should show the .csv filename with a non-zero file size
```

---

## Phase 4 — Substitute SQL Placeholders

Replace the three placeholders in `sql/copy_commands.sql` before executing:

| Placeholder | Value source |
|-------------|-------------|
| `<ACCOUNT_ID>` | `aws sts get-caller-identity --query Account --output text` |
| `<REGION>` | `aws configure get region` |
| `<GLUE_DB>` | `terraform output -raw spectrum_glue_database` |

One-shot substitution (bash):
```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGION=$(aws configure get region)
GLUE_DB=$(terraform output -raw spectrum_glue_database)

sed -i \
  -e "s/<ACCOUNT_ID>/${ACCOUNT_ID}/g" \
  -e "s/<REGION>/${REGION}/g" \
  -e "s/<GLUE_DB>/${GLUE_DB}/g" \
  sql/copy_commands.sql
```

Confirm no placeholders remain:
```bash
grep -n '<ACCOUNT_ID>\|<REGION>\|<GLUE_DB>' sql/copy_commands.sql
# Expected: no output
```

---

## Phase 5 — Connect to Redshift

The cluster has no public IP. Choose one option:

**Option A — AWS Query Editor v2 (browser, no network setup):**
1. AWS Console → Amazon Redshift → Query Editor v2
2. Credentials: cluster ID from `terraform output`, database `datawarehouse`, user `awsadmin`

**Option B — psql (requires VPN or bastion in the same VPC):**
```bash
HOST=$(terraform output -raw redshift_endpoint | cut -d: -f1)
psql -h $HOST -p 5439 -U awsadmin -d datawarehouse
```

**Option C — Redshift Data API (no VPN needed, uses IAM):**
```bash
# Execute a statement
STMT_ID=$(aws redshift-data execute-statement \
  --cluster-identifier $(terraform output -raw redshift_cluster_id) \
  --database datawarehouse --db-user admin \
  --sql "SELECT 1 AS connected;" \
  --query 'Id' --output text)

# Wait and fetch result
aws redshift-data get-statement-result --id $STMT_ID
```

---

## Phase 6 — Execute SQL

Run the full file (psql):
```bash
HOST=$(terraform output -raw redshift_endpoint | cut -d: -f1)
psql -h $HOST -p 5439 -U awsadmin -d datawarehouse -f sql/copy_commands.sql
```

Or paste sections in this order in Query Editor v2:
1. **Section 1** — CREATE TABLE + COPY for customers, orders, events
2. **Section 2** — Diagnostics (STL_LOAD_ERRORS, STL_LOAD_COMMITS)
3. **Section 3** — Spectrum external schema + external table + COUNT verify
4. **Section 4** — COPY vs Spectrum comparison queries

---

## Phase 7 — Manual Verification

### 7.1 Row counts
```sql
SELECT 'customers' AS tbl, COUNT(*) AS rows FROM customers
UNION ALL
SELECT 'orders',           COUNT(*)         FROM orders
UNION ALL
SELECT 'events',           COUNT(*)         FROM events;
```
Expected:
```
 tbl       | rows
-----------+---------
 customers |    3000
 orders    |   50000
 events    | 1000000
```

### 7.2 Load errors — must be zero
```sql
SELECT COUNT(*) AS error_count FROM stl_load_errors;
-- Expected: 0
```

If non-zero, inspect:
```sql
SELECT filename, line_number, colname, err_reason
FROM stl_load_errors
ORDER BY starttime DESC LIMIT 20;
```

### 7.3 COPY throughput log
```sql
SELECT query, trim(filename) AS file, lines_scanned, bytes_scanned, errors, starttime, endtime
FROM stl_load_commits
ORDER BY starttime DESC
LIMIT 10;
```
Expected: 3 entries, `errors = 0`, `bytes_scanned > 0` for each.

### 7.4 Data sanity
```sql
SELECT * FROM customers LIMIT 3;
SELECT * FROM orders    LIMIT 3;
SELECT * FROM events    LIMIT 3;
```
Check: `customer_name` is non-null text, `amount` is a positive decimal, `event_timestamp` is a valid timestamp.

### 7.5 Referential integrity
```sql
SELECT COUNT(*) AS orphan_orders
FROM orders o
WHERE NOT EXISTS (SELECT 1 FROM customers c WHERE c.customer_id = o.customer_id);
-- Expected: 0
```

### 7.6 Spectrum count matches loaded table
```sql
SELECT COUNT(*) AS spectrum_rows FROM spectrum_events.events_external;
-- Expected: 1000000
```

### 7.7 COPY vs Spectrum result parity
```sql
-- COPY (should finish in < 1 second)
SELECT event_type, COUNT(*) AS n
FROM events
GROUP BY event_type ORDER BY event_type;

-- Spectrum (should finish in 2–5 seconds)
SELECT event_type, COUNT(*) AS n
FROM spectrum_events.events_external
GROUP BY event_type ORDER BY event_type;
```
Expected: identical result sets, different execution times.

### 7.8 Cross-table join
```sql
SELECT c.customer_name,
       COUNT(o.order_id) AS order_count,
       SUM(o.amount)     AS total_spent
FROM customers c
LEFT JOIN orders o ON c.customer_id = o.customer_id
GROUP BY c.customer_id, c.customer_name
ORDER BY total_spent DESC
LIMIT 10;
```
Expected: 10 named customers, `total_spent` non-null for those with orders.

---

## Phase 8 — Teardown

```bash
terraform destroy -auto-approve

# Optional: remove generated CSVs
rm -rf data/customers data/orders data/events
```

Confirm cluster is gone:
```bash
aws redshift describe-clusters \
  --cluster-identifier aws-progressive-labs-dw-32 2>&1 | grep -i "clusternotfound\|error"
# Expected: ClusterNotFound error
```

Cost: `dc2.large` runs at ~$0.25/hr — destroy immediately after finishing.

---

## Success Checklist

- [ ] `generate_data.py` completes with correct row counts in all three subdirs
- [ ] `terraform apply` succeeds — `ClusterStatus = available`
- [ ] `aws s3 ls` confirms all three CSV files are present in their S3 prefixes
- [ ] No `<ACCOUNT_ID>` / `<REGION>` / `<GLUE_DB>` literals remain in the SQL file
- [ ] `stl_load_errors` COUNT = 0
- [ ] Row counts: customers = 3,000 | orders = 50,000 | events = 1,000,000
- [ ] Spectrum `events_external` COUNT = 1,000,000
- [ ] COPY vs Spectrum aggregation outputs match
- [ ] Cross-table join returns named customers with spend totals
- [ ] `terraform destroy` completes cleanly
