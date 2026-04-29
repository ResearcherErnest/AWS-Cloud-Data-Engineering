-- =============================================================================
-- Lab 3.2: COPY Command Optimization and Redshift Spectrum
-- Run these commands connected to the 'datawarehouse' database.
-- Replace <ACCOUNT_ID> and <REGION> with your values.
-- =============================================================================

-- 1. Create target table for COPY
CREATE TABLE IF NOT EXISTS customers (
    customer_id  INT          NOT NULL,
    first_name   VARCHAR(50),
    last_name    VARCHAR(50),
    email        VARCHAR(100),
    country      VARCHAR(50),
    signup_date  DATE,
    plan         VARCHAR(20)
)
DISTSTYLE EVEN
SORTKEY (signup_date);

-- 2. COPY from S3 (CSV format)
COPY customers
FROM 's3://data-lake-prod-<ACCOUNT_ID>/raw/test_customers.csv'
IAM_ROLE 'arn:aws:iam::<ACCOUNT_ID>:role/aws-progressive-labs-redshift-role'
CSV
IGNOREHEADER 1
REGION '<REGION>'
TIMEFORMAT 'auto';

-- 3. Verify load
SELECT COUNT(*) AS row_count FROM customers;
SELECT * FROM customers LIMIT 10;

-- 4. Check load errors
SELECT * FROM stl_load_errors ORDER BY starttime DESC LIMIT 20;

-- 5. Check COPY performance
SELECT query, trim(filename) AS file, lines_scanned, bytes_scanned,
       errors, starttime, endtime
FROM   stl_load_commits
ORDER  BY starttime DESC
LIMIT  10;

-- =============================================================================
-- Spectrum: query cold S3 data without loading it into Redshift
-- =============================================================================

-- 6. Create external schema pointing to Glue catalog
CREATE EXTERNAL SCHEMA IF NOT EXISTS spectrum_raw
FROM DATA CATALOG
DATABASE 'aws_progressive_labs_raw'
IAM_ROLE 'arn:aws:iam::<ACCOUNT_ID>:role/aws-progressive-labs-redshift-role'
REGION '<REGION>';

-- 7. Query Spectrum table (populated by Glue crawler in lab-2.1)
SELECT * FROM spectrum_raw.test_customers LIMIT 10;

-- 8. Join hot Redshift data with cold Spectrum data
SELECT   r.customer_id,
         r.email,
         s.plan       AS catalog_plan,
         r.plan       AS loaded_plan
FROM     customers r
JOIN     spectrum_raw.test_customers s USING (customer_id)
WHERE    r.plan != s.plan;  -- detect any discrepancies
