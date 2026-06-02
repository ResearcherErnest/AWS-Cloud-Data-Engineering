"""
Glue PySpark ETL: read raw Parquet from S3, deduplicate, write to processed/
"""
import sys

from awsglue.context import GlueContext
from awsglue.job import Job
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext

args = getResolvedOptions(sys.argv, ["JOB_NAME", "SOURCE_PATH", "TARGET_PATH"])

sc = SparkContext()
glue_context = GlueContext(sc)
spark = glue_context.spark_session
job = Job(glue_context)
job.init(args["JOB_NAME"], args)

df = spark.read.option("mergeSchema", "true").parquet(args["SOURCE_PATH"])

# Drop exact duplicates; if an 'id' column exists use it as dedup key
key_cols = ["id"] if "id" in df.columns else df.columns[:1]
processed = df.dropDuplicates(key_cols).na.drop(how="all")

processed.write.mode("overwrite").parquet(args["TARGET_PATH"])

print(f"ETL complete: wrote {processed.count()} records to {args['TARGET_PATH']}")
job.commit()
