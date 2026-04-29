-- =============================================================================
-- Lab 3.3: Table Design — DistKey, SortKey, and Compression Encodings
-- Connect to: datawarehouse database
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. EVEN distribution (default baseline — no DistKey)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS orders_even (
    order_id     BIGINT        NOT NULL,
    customer_id  INT           NOT NULL,
    order_date   DATE          NOT NULL,
    region       VARCHAR(30),
    amount       DECIMAL(10,2)
)
DISTSTYLE EVEN
SORTKEY (order_date);

-- -----------------------------------------------------------------------------
-- 2. KEY distribution on customer_id
--    Best when joining orders to customers on customer_id (co-located join)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS orders_distkey (
    order_id     BIGINT        NOT NULL,
    customer_id  INT           NOT NULL DISTKEY,
    order_date   DATE          NOT NULL,
    region       VARCHAR(30),
    amount       DECIMAL(10,2)
)
COMPOUND SORTKEY (order_date, region);

-- -----------------------------------------------------------------------------
-- 3. ALL distribution
--    Best for small dimension tables joined to large fact tables
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS dim_region (
    region_id   INT          NOT NULL,
    region_name VARCHAR(50),
    country     VARCHAR(50)
)
DISTSTYLE ALL
SORTKEY (region_id);

-- -----------------------------------------------------------------------------
-- 4. AUTO distribution (let Redshift decide — recommended for new tables)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS orders_auto (
    order_id     BIGINT        NOT NULL,
    customer_id  INT           NOT NULL,
    order_date   DATE          NOT NULL,
    region       VARCHAR(30),
    amount       DECIMAL(10,2)
)
DISTSTYLE AUTO
SORTKEY AUTO;

-- -----------------------------------------------------------------------------
-- 5. Compression encodings
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS orders_compressed (
    order_id     BIGINT   ENCODE DELTA    NOT NULL,
    customer_id  INT      ENCODE LZO      NOT NULL,
    order_date   DATE     ENCODE RUNLENGTH NOT NULL,
    region       VARCHAR(30) ENCODE BYTEDICT,
    amount       DECIMAL(10,2) ENCODE DELTA32K
)
DISTKEY (customer_id)
COMPOUND SORTKEY (order_date, region);

-- -----------------------------------------------------------------------------
-- 6. Analyse table distribution and skew
-- -----------------------------------------------------------------------------
SELECT   trim(name) AS table_name,
         diststyle,
         sortkey1,
         tbl_rows,
         size
FROM     svv_table_info
WHERE    schema = 'public'
ORDER BY tbl_rows DESC;

-- Check slice distribution (skew indicator)
SELECT   trim(name)                           AS table_name,
         slice,
         num_values,
         RATIO_TO_REPORT(num_values) OVER ()  AS fraction
FROM     svv_diskusage
WHERE    name IN ('orders_even','orders_distkey')
ORDER BY table_name, slice;

-- -----------------------------------------------------------------------------
-- 7. Query performance comparison: with and without SortKey filter
-- -----------------------------------------------------------------------------
EXPLAIN
SELECT SUM(amount) FROM orders_distkey WHERE order_date BETWEEN '2024-01-01' AND '2024-03-31';

EXPLAIN
SELECT SUM(amount) FROM orders_even WHERE order_date BETWEEN '2024-01-01' AND '2024-03-31';
