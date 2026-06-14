import os
import logging

log = logging.getLogger()


def env(name, default=None, required=False):
    val = os.environ.get(name, default)
    if required and not val:
        raise RuntimeError(f"Missing required environment variable: {name}")
    return val


SNOWFLAKE_ACCOUNT = env("SNOWFLAKE_ACCOUNT", required=True)
SNOWFLAKE_USER = env("SNOWFLAKE_USER", required=True)
SNOWFLAKE_ROLE = env("SNOWFLAKE_ROLE", "SYSADMIN")
SNOWFLAKE_WAREHOUSE = env("SNOWFLAKE_WAREHOUSE", required=True)
SNOWFLAKE_DATABASE = env("SNOWFLAKE_DATABASE", required=True)
CONTROL_SCHEMA = env("SNOWFLAKE_CONTROL_SCHEMA", "CONTROL")
SNOWFLAKE_SECRET_ID = env("SNOWFLAKE_SECRET_ID", required=True)
SNS_TOPIC_ARN = env("SNS_TOPIC_ARN", required=True)
ENVIRONMENT = env("ENVIRONMENT", "dev")
SNOWFLAKE_BRONZE_STAGE = env("SNOWFLAKE_BRONZE_STAGE", "")
WATCHED_PREFIX = env("WATCHED_PREFIX", "bronze/")


def derive_dataset_from_key(object_key):
    parts = [p for p in object_key.split("/") if p]
    if len(parts) >= 3:
        return parts[1].lower()
    if len(parts) == 2:
        return parts[0].lower()
    return None
