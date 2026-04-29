"""
Glue ETL job: read CSV from raw/, transform, write Parquet to processed/.

Job parameters (set via --default_arguments in Terraform):
  --SOURCE_PATH   s3://bucket/raw/
  --TARGET_PATH   s3://bucket/processed/
  --DATABASE_NAME aws_progressive_labs_processed
"""

import sys
from awsglue.context import GlueContext
from awsglue.job import Job
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from pyspark.sql import functions as F
from pyspark.sql.types import IntegerType, DateType, DecimalType

args = getResolvedOptions(
    sys.argv,
    ["JOB_NAME", "SOURCE_PATH", "TARGET_PATH", "DATABASE_NAME"],
)

sc = SparkContext()
glueContext = GlueContext(sc)
spark = glueContext.spark_session
job = Job(glueContext)
job.init(args["JOB_NAME"], args)

# --- Extract ---
df = spark.read.option("header", "true").option("inferSchema", "false").csv(args["SOURCE_PATH"])

# --- Transform ---
df_clean = (
    df.withColumnRenamed("customer_id", "customer_id")
      .withColumn("customer_id", F.col("customer_id").cast(IntegerType()))
      .withColumn("signup_date", F.to_date(F.col("signup_date"), "yyyy-MM-dd"))
      .withColumn("first_name", F.trim(F.col("first_name")))
      .withColumn("last_name", F.trim(F.col("last_name")))
      .withColumn("email", F.lower(F.trim(F.col("email"))))
      .withColumn("country", F.trim(F.col("country")))
      .withColumn("plan", F.lower(F.trim(F.col("plan"))))
      # Derived columns
      .withColumn("full_name", F.concat_ws(" ", F.col("first_name"), F.col("last_name")))
      .withColumn("signup_year", F.year(F.col("signup_date")))
      .withColumn("signup_month", F.month(F.col("signup_date")))
      .filter(F.col("customer_id").isNotNull())
)

# --- Load (Parquet, partitioned by plan) ---
df_clean.write.mode("overwrite").partitionBy("plan").parquet(args["TARGET_PATH"])

print(f"ETL complete. Rows processed: {df_clean.count()}")
job.commit()
