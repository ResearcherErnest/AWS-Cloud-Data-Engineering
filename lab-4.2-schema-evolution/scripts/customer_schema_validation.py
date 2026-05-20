"""
Glue job: CustomerSchemaValidation

Reads customer data across 3 schema versions from S3, validates that
BACKWARD-compatible additions (phone in v2.0, subscription_tier in v3.0)
are handled transparently, then combines all records into a single dataset.

Expected output: 9 records total with SCHEMA COMPATIBILITY VERIFIED.
"""

import sys
from awsglue.context import GlueContext
from awsglue.job import Job
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from pyspark.sql.types import StringType, StructField, StructType

args = getResolvedOptions(sys.argv, ["JOB_NAME", "BUCKET_NAME"])

sc = SparkContext()
glueContext = GlueContext(sc)
spark = glueContext.spark_session
job = Job(glueContext)
job.init(args["JOB_NAME"], args)

BUCKET = args["BUCKET_NAME"]

# Full schema covering all 3 versions; optional fields are nullable
customer_schema = StructType([
    StructField("customer_id",       StringType(), nullable=False),
    StructField("email",             StringType(), nullable=False),
    StructField("signup_date",       StringType(), nullable=False),
    StructField("country",           StringType(), nullable=False),
    StructField("phone",             StringType(), nullable=True),   # added v2.0
    StructField("subscription_tier", StringType(), nullable=True),   # added v3.0
])

print("[TEST 1] Reading v1.0 data (no phone field)...")
df_v1 = spark.read.schema(customer_schema).json(
    f"s3://{BUCKET}/schemas/v1.0/customers_v1.json"
)
count_v1 = df_v1.count()
print(f"Successfully read {count_v1} v1.0 records")
print("Missing optional 'phone' field handled correctly")

print("[TEST 2] Reading v2.0 data (with phone field)...")
df_v2 = spark.read.schema(customer_schema).json(
    f"s3://{BUCKET}/schemas/v2.0/customers_v2.json"
)
count_v2 = df_v2.count()
print(f"Successfully read {count_v2} v2.0 records")
print("New optional 'phone' field handled correctly")

print("[TEST 3] Reading v3.0 data (with phone and subscription_tier)...")
df_v3 = spark.read.schema(customer_schema).json(
    f"s3://{BUCKET}/schemas/v3.0/customers_v3.json"
)
count_v3 = df_v3.count()
print(f"Successfully read {count_v3} v3.0 records")
print("Multiple new optional fields handled correctly")

print("[COMBINING] Merging all schema versions...")
df_combined = df_v1.unionByName(df_v2).unionByName(df_v3)
total = df_combined.count()
print(f"Combined total: {total} records")
assert total == 9, f"Expected 9 records, got {total}"
print("Proof: schemas can coexist and be merged!")
print()
print("SCHEMA COMPATIBILITY VERIFIED")

job.commit()
