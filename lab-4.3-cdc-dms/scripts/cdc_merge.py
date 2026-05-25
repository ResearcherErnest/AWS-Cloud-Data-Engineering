import sys

from awsglue.context import GlueContext
from awsglue.job import Job
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from pyspark.sql import functions as F
from pyspark.sql.types import DoubleType, IntegerType, StringType, StructField, StructType


args = getResolvedOptions(sys.argv, ["JOB_NAME", "ACCOUNT_ID"])
sc = SparkContext()
glueContext = GlueContext(sc)
spark = glueContext.spark_session
job = Job(glueContext)
job.init(args["JOB_NAME"], args)

ACCOUNT_ID = args["ACCOUNT_ID"]
BUCKET = f"data-lake-prod-{ACCOUNT_ID}"
BASE_PATH = f"s3://{BUCKET}/cdc/orders"
SOURCE_PATH = f"{BASE_PATH}/source/source_orders.csv"
CHANGES_PATH = f"{BASE_PATH}/changes/*.csv"
OUTPUT_PATH = f"{BASE_PATH}/merged/"

source_schema = StructType([
    StructField("order_id", IntegerType(), False),
    StructField("customer_id", IntegerType(), True),
    StructField("order_date", StringType(), True),
    StructField("total_amount", DoubleType(), True),
    StructField("status", StringType(), True),
])

cdc_schema = StructType([
    StructField("operation", StringType(), False),
    StructField("order_id", IntegerType(), False),
    StructField("customer_id", IntegerType(), True),
    StructField("order_date", StringType(), True),
    StructField("total_amount", DoubleType(), True),
    StructField("status", StringType(), True),
    StructField("prev_status", StringType(), True),
])


try:
    print("=" * 70)
    print("ORDER CDC MERGE JOB - Apply changes to master table")
    print("=" * 70)

    print("\n[STEP 1] Loading initial source data...")
    df_source = spark.read.option("header", True).schema(source_schema).csv(SOURCE_PATH)
    source_count = df_source.count()
    print(f"Loaded {source_count} source records")
    df_source.show(3, truncate=False)

    df_master = df_source.select(
        "order_id",
        "customer_id",
        "order_date",
        "total_amount",
        "status",
    )

    print("\n[STEP 2] Loading CDC change files...")
    df_cdc = spark.read.option("header", True).schema(cdc_schema).csv(CHANGES_PATH)
    cdc_count = df_cdc.count()
    print(f"Loaded {cdc_count} CDC change records")

    df_insert = df_cdc.filter(F.col("operation") == "I").select(
        "order_id",
        "customer_id",
        "order_date",
        "total_amount",
        "status",
    )
    df_update = df_cdc.filter(F.col("operation") == "U").select(
        "order_id",
        "customer_id",
        "order_date",
        "total_amount",
        "status",
    )
    df_delete = df_cdc.filter(F.col("operation") == "D").select("order_id").distinct()

    insert_count = df_insert.count()
    update_count = df_update.count()
    delete_count = df_delete.count()
    print(f"  - INSERT: {insert_count} records")
    print(f"  - UPDATE: {update_count} records")
    print(f"  - DELETE: {delete_count} records")

    print("\n[STEP 3] Applying INSERT operations...")
    df_master = df_master.unionByName(df_insert)
    print(f"After INSERT: {df_master.count()} total records")

    print("\n[STEP 4] Applying UPDATE operations...")
    if update_count > 0:
        df_master = df_master.join(
            df_update.select("order_id").distinct(),
            on="order_id",
            how="left_anti",
        )
        df_master = df_master.unionByName(df_update)
        print(f"After UPDATE: {df_master.count()} total records")
    else:
        print("No UPDATE records")

    print("\n[STEP 5] Applying DELETE operations...")
    if delete_count > 0:
        df_master = df_master.join(df_delete, on="order_id", how="left_anti")
        print(f"After DELETE: {df_master.count()} total records")
    else:
        print("No DELETE records")

    print("\n[STEP 6] Verifying data quality...")
    master_count = df_master.count()
    df_deduped = df_master.dropDuplicates(["order_id"])
    dedup_count = df_deduped.count()

    if dedup_count == master_count:
        print(f"No duplicates found ({master_count} unique orders)")
    else:
        duplicates = master_count - dedup_count
        print(f"WARNING: Found {duplicates} duplicate orders")
        df_master = df_deduped
        master_count = dedup_count

    null_keys = df_master.filter(F.col("order_id").isNull()).count()
    if null_keys == 0:
        print("No null order_id values")
    else:
        print(f"WARNING: Found {null_keys} records with null order_id")

    print("\n[STEP 7] Writing merged data to S3...")
    df_master.write.mode("overwrite").parquet(OUTPUT_PATH)
    final_count = df_master.count()
    print(f"Written {final_count} merged records to {OUTPUT_PATH}")

    print("\n[STEP 8] Final data snapshot:")
    df_master.orderBy("order_id").show(20, truncate=False)

    print("\n" + "=" * 70)
    print("CDC MERGE SUMMARY")
    print("=" * 70)
    print(f"Source records:        {source_count}")
    print(f"Inserted:            +  {insert_count}")
    print(f"Updated:             ~  {update_count}")
    print(f"Deleted:             -  {delete_count}")
    print(f"Final merged records:  {final_count}")
    print("=" * 70)
    print("JOB COMPLETED SUCCESSFULLY")
except Exception as exc:
    print(f"\nERROR: {exc}")
    import traceback

    traceback.print_exc()
    raise
finally:
    job.commit()
