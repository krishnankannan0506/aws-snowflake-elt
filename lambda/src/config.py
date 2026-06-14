"""
Configuration + metadata resolution for the ingest Lambda.

The framework is metadata-driven: instead of hard-coding "this prefix -> this
table -> this pipeline", we read a small mapping table in Snowflake
(CONTROL.FILE_INGEST_CONFIG). Onboarding a new dataset becomes a metadata
insert, not a code change.

If the mapping table can't be reached (or has no row for the key), we fall back
to deriving the dataset from the second path segment, e.g.

    bronze/customer/customer_2026-06-10.csv  ->  dataset "customer"

so the pipeline still degrades gracefully.
"""
import os
import logging

log = logging.getLogger()


def env(name: str, default: str | None = None, required: bool = False) -> str:
    val = os.environ.get(name, default)
    if required and not val:
        raise RuntimeError(f"Missing required environment variable: {name}")
    return val


# ---- Static config sourced from Lambda environment variables -------------------
SNOWFLAKE_ACCOUNT = env("SNOWFLAKE_ACCOUNT", required=True)
SNOWFLAKE_USER = env("SNOWFLAKE_USER", required=True)
SNOWFLAKE_ROLE = env("SNOWFLAKE_ROLE", "SYSADMIN")
SNOWFLAKE_WAREHOUSE = env("SNOWFLAKE_WAREHOUSE", required=True)
SNOWFLAKE_DATABASE = env("SNOWFLAKE_DATABASE", required=True)   # SALES_DWH_DEV / _QA / _PROD
CONTROL_SCHEMA = env("SNOWFLAKE_CONTROL_SCHEMA", "CONTROL")

# Secrets Manager ARN/name that holds the PEM private key (+ optional passphrase)
SNOWFLAKE_SECRET_ID = env("SNOWFLAKE_SECRET_ID", required=True)

# SNS topic to publish ingest results to
SNS_TOPIC_ARN = env("SNS_TOPIC_ARN", required=True)

ENVIRONMENT = env("ENVIRONMENT", "dev")

# Only react to objects under this prefix (matches the S3 notification filter).
WATCHED_PREFIX = env("WATCHED_PREFIX", "bronze/")


def derive_dataset_from_key(object_key: str) -> str | None:
    """bronze/customer/file.csv -> 'customer'."""
    parts = [p for p in object_key.split("/") if p]
    # expect <prefix>/<dataset>/<file>
    if len(parts) >= 3:
        return parts[1].lower()
    if len(parts) == 2:
        return parts[0].lower()
    return None
