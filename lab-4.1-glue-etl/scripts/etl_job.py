"""
Glue ETL job: read messy CSV from raw/customers/, clean and standardize, write Parquet to processed/customers/.

Job parameters (set via --default_arguments in Terraform):
  --SOURCE_PATH   s3://bucket/raw/customers/
  --TARGET_PATH   s3://bucket/processed/customers/
  --DATABASE_NAME aws-progressive-labs_processed
"""

import sys
from awsglue.context import GlueContext
from awsglue.job import Job
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from pyspark.sql.functions import coalesce, col, current_timestamp, lit, lower, to_date, upper

args = getResolvedOptions(
    sys.argv,
    ["JOB_NAME", "SOURCE_PATH", "TARGET_PATH", "DATABASE_NAME"],
)

sc = SparkContext()
# Required: IAM policy denies PutObject without SSE header (DenyUnencryptedUploads)
sc._jsc.hadoopConfiguration().set("fs.s3.enableServerSideEncryption", "true")
sc._jsc.hadoopConfiguration().set("fs.s3.serverSideEncryptionAlgorithm", "AES256")
sc._jsc.hadoopConfiguration().set("fs.s3a.server-side-encryption-algorithm", "AES256")
glueContext = GlueContext(sc)
spark = glueContext.spark_session
job = Job(glueContext)
job.init(args["JOB_NAME"], args)

print("=" * 60)
print("CUSTOMER DATA ETL JOB")
print("=" * 60)

try:
    # --- Extract ---
    print("\n[1/3] EXTRACT: Reading raw customer data...")
    df = spark.read.csv(args["SOURCE_PATH"], header=True, inferSchema=True)
    initial_count = df.count()
    print(f"✓ Rows read: {initial_count}")

    # --- Transform ---
    print("\n[2/3] TRANSFORM: Cleaning and enriching data...")

    df_deduped = df.dropDuplicates(["customer_id"])
    dedupe_count = df_deduped.count()
    duplicates_removed = initial_count - dedupe_count
    print(f"✓ Duplicates removed: {duplicates_removed}")
    print(f"✓ Rows after deduplication: {dedupe_count}")

    df_clean = (
        df_deduped
        .withColumn("email", lower(col("email")))
        .withColumn("country", upper(col("country")))
        .withColumn("status", coalesce(col("status"), lit("unknown")))
        .withColumn("signup_date", to_date(col("signup_date"), "yyyy-MM-dd"))
        .withColumn("processed_at", current_timestamp())
        .withColumn("data_quality_score", lit(0.95))
    )
    print("✓ Standardization complete")
    print("✓ Metadata columns added")

    # --- Load ---
    print("\n[3/3] LOAD: Writing processed data to S3...")
    df_clean.write.mode("overwrite").parquet(args["TARGET_PATH"])
    final_count = df_clean.count()
    print(f"✓ Rows written: {final_count}")
    print(f"✓ Output path: {args['TARGET_PATH']}")

    print("\n" + "=" * 60)
    print("SAMPLE OF TRANSFORMED DATA (first 5 rows)")
    print("=" * 60)
    df_clean.show(5, truncate=False)

    print("\n" + "=" * 60)
    print("JOB COMPLETED SUCCESSFULLY ✓")
    print("=" * 60)

except Exception as e:
    print(f"\n✗ ERROR: {str(e)}")
    print("Check CloudWatch logs for details")
    raise

finally:
    job.commit()
