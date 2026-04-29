"""
Delta Lake ACID transactions demonstration on EMR + Spark.

Usage:
    spark-submit --packages io.delta:delta-core_2.12:2.4.0 \
        delta_lake_demo.py --delta_path s3://bucket/delta-tables/
"""

import argparse
from delta.tables import DeltaTable
from pyspark.sql import SparkSession
from pyspark.sql import functions as F
from pyspark.sql.types import IntegerType, StringType, DecimalType, StructField, StructType

parser = argparse.ArgumentParser()
parser.add_argument("--delta_path", required=True)
args = parser.parse_args()

spark = (
    SparkSession.builder
    .appName("DeltaLakeDemo")
    .config("spark.sql.extensions", "io.delta.sql.DeltaSparkSessionExtension")
    .config("spark.sql.catalog.spark_catalog", "org.apache.spark.sql.delta.catalog.DeltaCatalog")
    .getOrCreate()
)

TABLE_PATH = f"{args.delta_path}customers/"

# --- 1. Initial write (INSERT) ---
schema = StructType([
    StructField("customer_id", IntegerType(), False),
    StructField("name", StringType()),
    StructField("email", StringType()),
    StructField("plan", StringType()),
    StructField("balance", DecimalType(10, 2)),
])

initial_data = [
    (1001, "Alice Mensah", "alice@example.com", "premium", 250.00),
    (1002, "Kwame Asante", "kwame@example.com", "basic", 50.00),
    (1003, "Amara Diallo", "amara@example.com", "enterprise", 1500.00),
]

df = spark.createDataFrame(initial_data, schema)
df.write.format("delta").mode("overwrite").save(TABLE_PATH)
print("Initial write complete.")

# --- 2. UPDATE: upgrade plan for enterprise customer ---
delta_table = DeltaTable.forPath(spark, TABLE_PATH)
delta_table.update(
    condition=F.col("customer_id") == 1002,
    set={"plan": F.lit("premium"), "balance": F.col("balance") + F.lit(200.00)},
)
print("Update complete.")

# --- 3. DELETE: remove a cancelled account ---
delta_table.delete(condition=F.col("customer_id") == 1003)
print("Delete complete.")

# --- 4. MERGE (upsert) ---
upsert_data = [
    (1001, "Alice Mensah", "alice@example.com", "enterprise", 500.00),  # update
    (1004, "Chidi Okafor", "chidi@example.com", "basic", 30.00),        # insert
]
df_upsert = spark.createDataFrame(upsert_data, schema)

delta_table.alias("target").merge(
    df_upsert.alias("source"),
    "target.customer_id = source.customer_id",
).whenMatchedUpdateAll().whenNotMatchedInsertAll().execute()
print("Merge (upsert) complete.")

# --- 5. Time travel: read version 0 (original) ---
df_v0 = spark.read.format("delta").option("versionAsOf", 0).load(TABLE_PATH)
print("Version 0 (initial write):")
df_v0.show()

# --- 6. Current state ---
print("Current state:")
spark.read.format("delta").load(TABLE_PATH).show()

# --- 7. History ---
delta_table.history().select("version", "timestamp", "operation").show()

spark.stop()
