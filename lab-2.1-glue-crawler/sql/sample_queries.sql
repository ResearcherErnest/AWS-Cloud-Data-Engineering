-- Run these queries in the Athena console after the crawler has populated the catalog.
-- Select the workgroup: aws-progressive-labs-lab-workgroup

-- List all tables discovered in the raw catalog
SHOW TABLES IN aws_progressive_labs_raw;

-- Preview the test_customers table
SELECT *
FROM   aws_progressive_labs_raw.test_customers
LIMIT  10;

-- Count rows per plan tier
SELECT   plan,
         COUNT(*) AS customer_count
FROM     aws_progressive_labs_raw.test_customers
GROUP BY plan
ORDER BY customer_count DESC;

-- Customers from Ghana
SELECT   customer_id,
         first_name || ' ' || last_name AS full_name,
         signup_date
FROM     aws_progressive_labs_raw.test_customers
WHERE    country = 'Ghana'
ORDER BY signup_date;
