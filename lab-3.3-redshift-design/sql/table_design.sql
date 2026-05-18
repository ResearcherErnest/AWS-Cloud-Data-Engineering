-- =============================================================================
-- Lab 3.3: Table Design — DISTKEY, SORTKEY, and Compression Encodings
--
-- Prerequisites: data already in S3 from Lab 3.2
--   s3://data-lake-prod-<ACCOUNT_ID>/raw/customers/customers.csv  (3,000 rows)
--   s3://data-lake-prod-<ACCOUNT_ID>/raw/orders/orders.csv        (50,000 rows)
--   s3://data-lake-prod-<ACCOUNT_ID>/raw/events/events.csv        (1,000,000 rows)
--
-- Replace placeholders before running:
--   <ACCOUNT_ID>  ->  your 12-digit AWS account ID
--   <REGION>      ->  e.g. us-east-1
-- =============================================================================

-- =============================================================================
-- SECTION 1: Inspect existing table structure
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

-- Overview: dist style, sort keys, encoding, row count, size
SELECT   trim(schema) AS schema,
         trim("table") AS table_name,
         diststyle,
         sortkey1,
         encoded,
         tbl_rows,
         size AS size_mb
FROM     svv_table_info
WHERE    schema = 'public'
ORDER BY tbl_rows DESC;

-- Column-level details: encoding per column
SELECT   trim(tablename)  AS table_name,
         trim("column")   AS column_name,
         trim(type)       AS data_type,
         trim(encoding)   AS encoding
FROM     pg_table_def
WHERE    schemaname = 'public'
  AND    tablename IN ('customers','orders','events')
ORDER BY tablename, "column";

-- SECTION 2: Distribution style comparison (educational)
-- =============================================================================

-- 2a. EVEN distribution — rows spread randomly across all slices (default)
DROP TABLE IF EXISTS orders_even;
CREATE TABLE orders_even (
    order_id    BIGINT        NOT NULL,
    customer_id INT           NOT NULL,
    order_date  DATE          NOT NULL,
    region      VARCHAR(30),
    amount      DECIMAL(10,2)
)
DISTSTYLE EVEN
SORTKEY (order_date);

-- 2b. KEY distribution — all rows for a key value land on the same slice
--     Best when joining orders to customers on customer_id (co-located join)
DROP TABLE IF EXISTS orders_distkey;
CREATE TABLE orders_distkey (
    order_id    BIGINT        NOT NULL,
    customer_id INT           NOT NULL DISTKEY,
    order_date  DATE          NOT NULL,
    region      VARCHAR(30),
    amount      DECIMAL(10,2)
)
COMPOUND SORTKEY (order_date, region);

-- 2c. ALL distribution — full copy on every node slice
--     Best for small dimension tables joined to large fact tables
DROP TABLE IF EXISTS dim_region;
CREATE TABLE dim_region (
    region_id   INT          NOT NULL,
    region_name VARCHAR(50),
    country     VARCHAR(50)
)
DISTSTYLE ALL
SORTKEY (region_id);

-- 2d. AUTO distribution — Redshift chooses based on table size (recommended default)
DROP TABLE IF EXISTS orders_auto;
CREATE TABLE orders_auto (
    order_id    BIGINT        NOT NULL,
    customer_id INT           NOT NULL,
    order_date  DATE          NOT NULL,
    region      VARCHAR(30),
    amount      DECIMAL(10,2)
)
DISTSTYLE AUTO
SORTKEY AUTO;

-- SECTION 3: Optimized core tables — DISTKEY + SORTKEY (no compression yet)
-- =============================================================================

-- 3a. customers — DISTKEY on customer_id (join key), SORTKEY on signup_date (date range queries)
DROP TABLE IF EXISTS customers;
CREATE TABLE customers (
    customer_id    INTEGER DISTKEY NOT NULL,
    customer_name  VARCHAR(100),
    country        VARCHAR(50),
    signup_date    DATE SORTKEY,
    lifetime_value NUMERIC(12,2)
);

-- 3b. orders — DISTKEY on customer_id (co-located join with customers), SORTKEY on order_date
DROP TABLE IF EXISTS orders;
CREATE TABLE orders (
    order_id    INTEGER       NOT NULL,
    customer_id INTEGER DISTKEY,
    product     VARCHAR(100),
    amount      NUMERIC(10,2),
    order_date  DATE SORTKEY
);

-- 3c. events — DISTKEY on user_id (query by user), COMPOUND SORTKEY on (timestamp, event_type)
--     COMPOUND: timestamp is primary filter (date range), event_type is secondary (grouping)
DROP TABLE IF EXISTS events;
CREATE TABLE events (
    event_id         INTEGER NOT NULL,
    user_id          INTEGER DISTKEY,
    event_type       VARCHAR(50),
    event_timestamp  TIMESTAMP,
    session_id       VARCHAR(20),
    duration_seconds INTEGER
)
DISTSTYLE KEY
COMPOUND SORTKEY (event_timestamp, event_type);

-- SECTION 4: COPY data into optimized tables
-- =============================================================================

COPY customers (customer_id, customer_name, country, signup_date, lifetime_value)
FROM 's3://data-lake-prod-683620639942/raw/customers/'
IAM_ROLE 'arn:aws:iam::683620639942:role/aws-progressive-labs-redshift-role'
FORMAT CSV DELIMITER ',' IGNOREHEADER 1
MAXERROR 100 COMPUPDATE OFF STATUPDATE ON REGION 'us-east-1';

COPY orders (order_id, customer_id, product, amount, order_date)
FROM 's3://data-lake-prod-683620639942/raw/orders/'
IAM_ROLE 'arn:aws:iam::683620639942:role/aws-progressive-labs-redshift-role'
FORMAT CSV DELIMITER ',' IGNOREHEADER 1
MAXERROR 100 COMPUPDATE OFF STATUPDATE ON REGION 'us-east-1';

COPY events (event_id, user_id, event_type, event_timestamp, session_id, duration_seconds)
FROM 's3://data-lake-prod-683620639942/raw/events/'
IAM_ROLE 'arn:aws:iam::683620639942:role/aws-progressive-labs-redshift-role'
FORMAT CSV DELIMITER ',' IGNOREHEADER 1 TIMEFORMAT 'auto'
MAXERROR 100 COMPUPDATE OFF STATUPDATE ON REGION 'us-east-1';

-- Verify
SELECT 'customers' AS tbl, COUNT(*) AS rows FROM customers
UNION ALL SELECT 'orders',  COUNT(*) FROM orders
UNION ALL SELECT 'events',  COUNT(*) FROM events;

-- SECTION 5: ANALYZE COMPRESSION — get encoding recommendations per column
-- =============================================================================

ANALYZE COMPRESSION customers;
ANALYZE COMPRESSION orders;
ANALYZE COMPRESSION events;

-- SECTION 6: Recreate core tables WITH compression encodings
--
-- Encoding guide:
--   RAW     — DISTKEY columns and small integers (no benefit from compression)
--   DELTA   — incrementing integers, dates, timestamps (excellent for time-series)
--   ZSTD    — general-purpose best ratio (strings, numerics, mixed)
--   LZO     — fast decompression (high-read columns, low-cardinality strings)
--   BYTEDICT— low-cardinality categoricals like country, event_type (<256 distinct values)
-- =============================================================================

-- 6a. customers with compression
DROP TABLE IF EXISTS customers;
CREATE TABLE customers (
    customer_id    INTEGER        DISTKEY ENCODE RAW,
    customer_name  VARCHAR(100)   ENCODE ZSTD,
    country        VARCHAR(50)    ENCODE BYTEDICT,
    signup_date    DATE           SORTKEY ENCODE DELTA,
    lifetime_value NUMERIC(12,2)  ENCODE ZSTD
);

-- 6b. orders with compression
DROP TABLE IF EXISTS orders;
CREATE TABLE orders (
    order_id    INTEGER        ENCODE DELTA,
    customer_id INTEGER        DISTKEY ENCODE RAW,
    product     VARCHAR(100)   ENCODE ZSTD,
    amount      NUMERIC(10,2)  ENCODE ZSTD,
    order_date  DATE           SORTKEY ENCODE DELTA
);

-- 6c. events with compression (COMPOUND SORTKEY defined at table level)
DROP TABLE IF EXISTS events;
CREATE TABLE events (
    event_id         INTEGER    ENCODE DELTA,
    user_id          INTEGER    DISTKEY ENCODE RAW,
    event_type       VARCHAR(50) ENCODE BYTEDICT,
    event_timestamp  TIMESTAMP  ENCODE DELTA,
    session_id       VARCHAR(20) ENCODE LZO,
    duration_seconds INTEGER    ENCODE DELTA
)
DISTSTYLE KEY
COMPOUND SORTKEY (event_timestamp, event_type);

-- SECTION 7: Reload data into compressed tables
-- =============================================================================

COPY customers (customer_id, customer_name, country, signup_date, lifetime_value)
FROM 's3://data-lake-prod-683620639942/raw/customers/'
IAM_ROLE 'arn:aws:iam::683620639942:role/aws-progressive-labs-redshift-role'
FORMAT CSV DELIMITER ',' IGNOREHEADER 1
MAXERROR 100 COMPUPDATE OFF STATUPDATE ON REGION 'us-east-1';

COPY orders (order_id, customer_id, product, amount, order_date)
FROM 's3://data-lake-prod-683620639942/raw/orders/'
IAM_ROLE 'arn:aws:iam::683620639942:role/aws-progressive-labs-redshift-role'
FORMAT CSV DELIMITER ',' IGNOREHEADER 1
MAXERROR 100 COMPUPDATE OFF STATUPDATE ON REGION 'us-east-1';

COPY events (event_id, user_id, event_type, event_timestamp, session_id, duration_seconds)
FROM 's3://data-lake-prod-683620639942/raw/events/'
IAM_ROLE 'arn:aws:iam::683620639942:role/aws-progressive-labs-redshift-role'
FORMAT CSV DELIMITER ',' IGNOREHEADER 1 TIMEFORMAT 'auto'
MAXERROR 100 COMPUPDATE OFF STATUPDATE ON REGION 'us-east-1';

-- SECTION 8: Performance tests
-- =============================================================================

-- 8.1 Single-customer lookup — DISTKEY on customer_id puts all rows on one slice
SELECT * FROM customers WHERE customer_id = 5;

-- 8.2 Co-located join — both tables share DISTKEY(customer_id), no data redistribution
SELECT c.customer_id,
       c.customer_name,
       COUNT(o.order_id)  AS order_count,
       SUM(o.amount)      AS total_spent
FROM   customers c
JOIN   orders o ON c.customer_id = o.customer_id
GROUP  BY c.customer_id, c.customer_name
ORDER  BY total_spent DESC;

-- 8.3 Date range query — SORTKEY on order_date enables block pruning
SELECT order_date,
       COUNT(*)    AS order_count,
       SUM(amount) AS daily_revenue
FROM   orders
WHERE  order_date >= '2024-01-15'
GROUP  BY order_date
ORDER  BY order_date;

-- 8.4 Event aggregation — COMPOUND SORTKEY prunes by timestamp, then event_type
SELECT event_type,
       COUNT(*)                AS event_count,
       AVG(duration_seconds)   AS avg_duration_secs,
       MAX(duration_seconds)   AS max_duration_secs
FROM   events
WHERE  event_timestamp >= '2024-02-01'
GROUP  BY event_type
ORDER  BY event_count DESC;

-- 8.5 EXPLAIN plans — compare EVEN vs DISTKEY join cost
EXPLAIN
SELECT c.customer_name, SUM(o.amount)
FROM   customers c JOIN orders o ON c.customer_id = o.customer_id
GROUP  BY c.customer_name;

-- SECTION 9: Distribution skew analysis
-- =============================================================================

-- Table-level overview after loading
SELECT   trim("table")  AS table_name,
         diststyle,
         sortkey1,
         encoded,
         tbl_rows,
         size              AS size_mb,
         pct_used
FROM     svv_table_info
WHERE    schema = 'public'
  AND    table_name IN ('customers','orders','events')
ORDER BY tbl_rows DESC;

-- Slice-level row distribution — detect skew (ideal: equal rows per slice)
SELECT   trim(name)                           AS table_name,
         slice,
         num_values                           AS rows_on_slice,
         RATIO_TO_REPORT(num_values) OVER ()  AS fraction
FROM     svv_diskusage
WHERE    name IN ('customers','orders','events')
ORDER BY table_name, slice;

-- Check sortkey and distkey per table
SELECT   n.nspname                                              AS schema_name,
         c.relname                                              AS table_name,
         MAX(CASE WHEN a.attisdistkey THEN a.attname END)       AS distkey,
         MAX(CASE WHEN a.attsortkeyord = 1 THEN a.attname END)  AS sortkey1,
         MAX(CASE WHEN a.attsortkeyord = 2 THEN a.attname END)  AS sortkey2,
         MAX(CASE WHEN a.attsortkeyord = 3 THEN a.attname END)  AS sortkey3
FROM     pg_class     c
JOIN     pg_namespace n ON n.oid = c.relnamespace
JOIN     pg_attribute a ON a.attrelid = c.oid
WHERE    n.nspname = 'public'
  AND    c.relname IN ('customers','orders','events')
  AND    a.attnum > 0          -- skip system columns
GROUP BY n.nspname, c.relname
ORDER BY table_name;
