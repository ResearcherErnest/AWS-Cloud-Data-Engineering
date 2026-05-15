-- =============================================================================
-- Lab 3.2: COPY Command Optimization and Redshift Spectrum
--
-- Prerequisites — upload sample CSVs to S3 before running:
--   s3://data-lake-prod-<ACCOUNT_ID>/raw/customers/customers.csv
--   s3://data-lake-prod-<ACCOUNT_ID>/raw/orders/orders.csv
--   s3://data-lake-prod-<ACCOUNT_ID>/raw/events/events.csv
--
-- Replace these placeholders before executing:
--   <ACCOUNT_ID>  → your 12-digit AWS account ID
--   <REGION>      → e.g. us-east-1
--   <GLUE_DB>     → run: terraform output spectrum_glue_database
-- =============================================================================

-- =============================================================================
-- SECTION 1: COPY — bulk-load hot data into Redshift
-- =============================================================================

-- 1a. Customers table

CREATE TABLE IF NOT EXISTS customers (
    customer_id    INTEGER        NOT NULL,
    customer_name  VARCHAR(100),
    country        VARCHAR(50),
    signup_date    DATE,
    lifetime_value NUMERIC(12,2)
)
DISTSTYLE EVEN
SORTKEY (signup_date);

COPY customers (customer_id, customer_name, country, signup_date, lifetime_value)
FROM 's3://data-lake-prod-683620639942/raw/customers/'
IAM_ROLE 'arn:aws:iam::683620639942:role/aws-progressive-labs-redshift-role'
FORMAT CSV
DELIMITER ','
IGNOREHEADER 1
MAXERROR 100
COMPUPDATE ON
STATUPDATE ON
REGION 'us-east-1';

SELECT COUNT(*) AS customer_count FROM customers;
SELECT * FROM customers LIMIT 5;

-- 1b. Orders table

CREATE TABLE IF NOT EXISTS orders (
    order_id    INTEGER        NOT NULL,
    customer_id INTEGER,
    product     VARCHAR(100),
    amount      NUMERIC(10,2),
    order_date  DATE
)
DISTSTYLE KEY DISTKEY (customer_id)
SORTKEY (order_date);

COPY orders (order_id, customer_id, product, amount, order_date)
FROM 's3://data-lake-prod-683620639942/raw/orders/'
IAM_ROLE 'arn:aws:iam::683620639942:role/aws-progressive-labs-redshift-role'
FORMAT CSV
DELIMITER ','
IGNOREHEADER 1
MAXERROR 100
COMPUPDATE ON
STATUPDATE ON
REGION 'us-east-1';

SELECT COUNT(*) AS order_count FROM orders;
SELECT * FROM orders LIMIT 5;

-- 1c. Events table  (event_timestamp avoids the SQL reserved keyword 'timestamp')

CREATE TABLE IF NOT EXISTS events (
    event_id         INTEGER    NOT NULL,
    user_id          INTEGER,
    event_type       VARCHAR(50),
    event_timestamp  TIMESTAMP,
    session_id       VARCHAR(20),
    duration_seconds INTEGER
)
DISTSTYLE EVEN
SORTKEY (event_timestamp);

COPY events (event_id, user_id, event_type, event_timestamp, session_id, duration_seconds)
FROM 's3://data-lake-prod-683620639942/raw/events/'
IAM_ROLE 'arn:aws:iam::683620639942:role/aws-progressive-labs-redshift-role'
FORMAT CSV
DELIMITER ','
IGNOREHEADER 1
MAXERROR 100
COMPUPDATE ON
STATUPDATE ON
REGION 'us-east-1'
TIMEFORMAT 'auto';

-- Verify all three tables loaded
SELECT 'customers' AS table_name, COUNT(*) AS row_count FROM customers
UNION ALL
SELECT 'orders',                   COUNT(*)               FROM orders
UNION ALL
SELECT 'events',                   COUNT(*)               FROM events;

-- =============================================================================
-- SECTION 2: Diagnostics
-- =============================================================================

-- Load errors
SELECT * FROM stl_load_errors ORDER BY starttime DESC LIMIT 20;

-- COPY throughput (bytes scanned, duration, errors per file)
SELECT query,
       trim(filename)  AS file,
       lines_scanned,
       bytes_scanned,
       errors,
       starttime,
       endtime
FROM   stl_load_commits
ORDER  BY starttime DESC
LIMIT  15;

-- =============================================================================
-- SECTION 3: Spectrum — query cold S3 data without loading into Redshift
-- =============================================================================

-- 3a. External schema backed by Glue catalog
--     <GLUE_DB> = output of: terraform output spectrum_glue_database
CREATE EXTERNAL SCHEMA IF NOT EXISTS spectrum_events
FROM DATA CATALOG
DATABASE 'aws-progressive-labs_spectrum'
IAM_ROLE 'arn:aws:iam::683620639942:role/aws-progressive-labs-redshift-role'
REGION 'us-east-1';

-- 3b. External table — data stays in S3, never loaded into Redshift
CREATE EXTERNAL TABLE spectrum_events.events_external (
    event_id         INTEGER,
    user_id          INTEGER,
    event_type       VARCHAR(50),
    event_timestamp  TIMESTAMP,
    session_id       VARCHAR(20),
    duration_seconds INTEGER
)
ROW FORMAT DELIMITED
FIELDS TERMINATED BY ','
STORED AS TEXTFILE
LOCATION 's3://data-lake-prod-683620639942/raw/events/'
TABLE PROPERTIES ('skip.header.line.count' = '1');

-- 3c. Verify Spectrum query
SELECT COUNT(*) AS external_event_count FROM spectrum_events.events_external;

-- =============================================================================
-- SECTION 4: COPY vs Spectrum comparison
-- =============================================================================

-- Same aggregation on COPY-loaded data  (fast: <1s — data lives in cluster)
SELECT event_type,
       COUNT(*)               AS event_count,
       AVG(duration_seconds)  AS avg_duration_secs
FROM   events
GROUP  BY event_type
ORDER  BY event_count DESC;

-- Same aggregation via Spectrum  (2–3s — S3 network latency, cheaper for rare queries)
SELECT event_type,
       COUNT(*)               AS event_count,
       AVG(duration_seconds)  AS avg_duration_secs
FROM   spectrum_events.events_external
GROUP  BY event_type
ORDER  BY event_count DESC;

-- Customer spend summary: join across COPY-loaded tables
SELECT c.customer_name,
       COUNT(o.order_id)  AS order_count,
       SUM(o.amount)      AS total_spent
FROM   customers c
LEFT JOIN orders o ON c.customer_id = o.customer_id
GROUP  BY c.customer_id, c.customer_name
ORDER  BY total_spent DESC;
