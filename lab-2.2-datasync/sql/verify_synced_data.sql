-- =============================================================
-- Lab 2.2: DataSync Batch Ingestion - Athena Validation Queries
-- Module 2.2 PDF, Part 6 (Step 6.2) and Part 7
-- Run these in Athena AFTER the DataSync task completes.
-- =============================================================
--
-- PREREQUISITES (must exist before running these queries):
--   1. A Glue Data Catalog database named "raw_data" must exist.
--      This was created in Lab 2.1 (S3 Data Lake + Glue Crawler).
--   2. The Glue crawler from Lab 2.1 must have crawled the s3://.../raw/ prefix,
--      creating tables: customer_master, sales_history, transaction_log.
--   3. After the DataSync task copies files into s3://.../processed/, you can
--      either (a) re-run the crawler pointed at processed/, or (b) query the
--      raw/ tables below since DataSync is syncing raw/ → processed/ and the
--      source data is what Athena reads via the existing Glue tables.
--
-- NOTE: If the tables do not exist, run the Glue crawler from Lab 2.1 first,
--       or create tables manually:  CREATE EXTERNAL TABLE raw_data.customer_master ...
-- =============================================================

-- STEP 1: Verify customer data was synced to processed/
-- Expected: returns rows equal to --customers count used in generate_dummy_data.py
SELECT *
FROM raw_data.customer_master
LIMIT 10;

-- STEP 2: Verify sales data
SELECT *
FROM raw_data.sales_history
LIMIT 10;

-- STEP 3: Verify transaction log
SELECT *
FROM raw_data.transaction_log
LIMIT 10;

-- STEP 4: Count rows in each table (quick sanity check)
SELECT 'customer_master' AS table_name, COUNT(*) AS row_count
FROM raw_data.customer_master

UNION ALL

SELECT 'sales_history', COUNT(*)
FROM raw_data.sales_history

UNION ALL

SELECT 'transaction_log', COUNT(*)
FROM raw_data.transaction_log;

-- STEP 5: After incremental sync - verify new_customers.csv was picked up
SELECT *
FROM raw_data.new_customers
LIMIT 10;

-- STEP 6: Join customers to their sales (data integrity check)
SELECT
    c.customer_id,
    c.name,
    COUNT(s.sale_id)      AS total_sales,
    SUM(s.amount)         AS total_revenue,
    MIN(s.sale_date)      AS first_sale,
    MAX(s.sale_date)      AS last_sale
FROM raw_data.customer_master c
LEFT JOIN raw_data.sales_history s
    ON c.customer_id = s.customer_id
GROUP BY c.customer_id, c.name
ORDER BY total_revenue DESC
LIMIT 20;

-- STEP 7: Payment status breakdown
SELECT
    status,
    payment_method,
    COUNT(*)                    AS num_transactions,
    SUM(s.amount)               AS total_amount
FROM raw_data.transaction_log t
JOIN raw_data.sales_history s ON t.sale_id = s.sale_id
GROUP BY status, payment_method
ORDER BY total_amount DESC;
