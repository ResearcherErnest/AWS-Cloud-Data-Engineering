"""Validate that the pipeline input contains all required fields."""


REQUIRED_FIELDS = ["source_s3_bucket", "source_s3_prefix", "target_glue_job"]


def handler(event, context):
    for field in REQUIRED_FIELDS:
        if not event.get(field):
            return {
                "valid": False,
                "error": f"Missing required field: {field}",
            }

    return {
        "valid": True,
        "source_s3_bucket": event["source_s3_bucket"],
        "source_s3_prefix": event["source_s3_prefix"],
        "target_glue_job": event["target_glue_job"],
    }
