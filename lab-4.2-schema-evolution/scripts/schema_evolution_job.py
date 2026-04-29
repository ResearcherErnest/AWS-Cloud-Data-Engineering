"""
Glue job demonstrating schema evolution using DynamicFrames.

Reads data with two different schemas (v1 and v2) and handles the
added/removed columns gracefully using resolvechoice and dropnullfields.
"""

import sys
from awsglue.context import GlueContext
from awsglue.dynamicframe import DynamicFrame
from awsglue.job import Job
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from pyspark.sql import functions as F

args = getResolvedOptions(
    sys.argv,
    ["JOB_NAME", "SOURCE_PATH", "TARGET_PATH", "REGISTRY_NAME", "SCHEMA_NAME"],
)

sc = SparkContext()
glueContext = GlueContext(sc)
spark = glueContext.spark_session
job = Job(glueContext)
job.init(args["JOB_NAME"], args)

# --- Simulate v1 data: {event_id, user_id, event_type, timestamp} ---
v1_data = [
    ("e001", "u100", "page_view", 1704067200),
    ("e002", "u101", "purchase",  1704070800),
]
df_v1 = spark.createDataFrame(v1_data, ["event_id", "user_id", "event_type", "timestamp"])

# --- Simulate v2 data: adds 'country' and 'value'; drops nothing (BACKWARD compatible) ---
v2_data = [
    ("e003", "u102", "add_to_cart", 1704074400, "Ghana",  25.99),
    ("e004", "u103", "purchase",    1704078000, "Nigeria", 149.00),
]
df_v2 = spark.createDataFrame(v2_data, ["event_id", "user_id", "event_type", "timestamp", "country", "value"])

# --- Union with schema evolution: missing columns become null ---
df_merged = df_v1.unionByName(df_v2, allowMissingColumns=True)

# --- Convert to DynamicFrame and resolve choice types ---
dyf = DynamicFrame.fromDF(df_merged, glueContext, "merged_events")
dyf_resolved = ResolveChoice.apply(dyf, choice="make_struct")
dyf_clean = DropNullFields.apply(dyf_resolved)

# --- Write Parquet output ---
glueContext.write_dynamic_frame.from_options(
    frame=dyf_clean,
    connection_type="s3",
    connection_options={"path": args["TARGET_PATH"], "partitionKeys": ["event_type"]},
    format="parquet",
)

print(f"Schema evolution job complete. Output rows: {dyf_clean.count()}")
job.commit()
