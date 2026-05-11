-- Run these queries in the Athena console.
-- IMPORTANT: Select workgroup "aws-progressive-labs-lab-workgroup" before running.
-- Database name contains hyphens, so it must be wrapped in double quotes.

-- List all tables in the raw catalog
SHOW TABLES IN "aws-progressive-labs_raw";

-- Preview all customer records
SELECT *
FROM   "aws-progressive-labs_raw".test_customers
LIMIT  10;

-- Count customers per country
SELECT   country,
         COUNT(*) AS customer_count
FROM     "aws-progressive-labs_raw".test_customers
GROUP BY country
ORDER BY customer_count DESC;

-- Customers from Ghana
SELECT   customer_id,
         name,
         created_date
FROM     "aws-progressive-labs_raw".test_customers
WHERE    country = 'Ghana'
ORDER BY created_date;

-- Top spenders (purchase_amount > 100)
SELECT   name,
         country,
         purchase_amount
FROM     "aws-progressive-labs_raw".test_customers
WHERE    purchase_amount > 100
ORDER BY purchase_amount DESC;

-- Preview all orders
SELECT *
FROM   "aws-progressive-labs_raw".test_orders
LIMIT  10;

-- Orders by status
SELECT   status,
         COUNT(*)        AS order_count,
         SUM(total_amount) AS total_revenue
FROM     "aws-progressive-labs_raw".test_orders
GROUP BY status
ORDER BY total_revenue DESC;

-- Join customers and orders
SELECT   c.name,
         c.country,
         o.order_id,
         o.order_date,
         o.total_amount,
         o.status
FROM     "aws-progressive-labs_raw".test_customers c
JOIN     "aws-progressive-labs_raw".test_orders    o
  ON     c.customer_id = o.customer_id
ORDER BY o.order_date DESC;
