"""
Snowflake interactions for the ingest Lambda.

Flow per uploaded file:
  1. Resolve the dataset -> (bronze_table, stage, stage_subpath, pipeline_name)
     from CONTROL.FILE_INGEST_CONFIG (metadata-driven), with a safe fallback.
  2. COPY INTO the Bronze raw table, loading ONLY the file that just landed
     (FILES=(...)). Snowflake's COPY load history makes re-delivery idempotent.
  3. CALL CONTROL.SP_LOAD_PIPELINE(<pipeline_name>) to run Bronze -> Silver.
  4. Return a structured result for SNS notification + the run log.

Auth: key-pair (JWT). The PEM private key is pulled from Secrets Manager so no
secret material lives in the Lambda env or in Terraform state.
"""
import json
import logging

import boto3
import snowflake.connector
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.backends import default_backend

import config as cfg

log = logging.getLogger()

_secrets = boto3.client("secretsmanager")


def _load_private_key() -> bytes:
    """Fetch PEM private key (+ optional passphrase) from Secrets Manager and
    return it as DER bytes for the Snowflake connector."""
    secret = _secrets.get_secret_value(SecretId=cfg.SNOWFLAKE_SECRET_ID)
    raw = secret.get("SecretString") or secret["SecretBinary"]
    try:
        blob = json.loads(raw)
        pem = blob["private_key"].encode()
        passphrase = blob.get("passphrase")
    except (json.JSONDecodeError, TypeError):
        # Secret stored as a raw PEM string
        pem = raw.encode() if isinstance(raw, str) else raw
        passphrase = None

    pkey = serialization.load_pem_private_key(
        pem,
        password=passphrase.encode() if passphrase else None,
        backend=default_backend(),
    )
    return pkey.private_bytes(
        encoding=serialization.Encoding.DER,
        format=serialization.PrivateFormat.PKCS8,
        encryption_algorithm=serialization.NoEncryption(),
    )


def connect():
    return snowflake.connector.connect(
        account=cfg.SNOWFLAKE_ACCOUNT,
        user=cfg.SNOWFLAKE_USER,
        role=cfg.SNOWFLAKE_ROLE,
        warehouse=cfg.SNOWFLAKE_WAREHOUSE,
        database=cfg.SNOWFLAKE_DATABASE,
        schema=cfg.CONTROL_SCHEMA,
        private_key=_load_private_key(),
        session_parameters={"QUERY_TAG": f"itax-elt-lambda:{cfg.ENVIRONMENT}"},
        client_session_keep_alive=False,
    )


def resolve_mapping(cur, object_key: str) -> dict | None:
    """Look up the ingest mapping for the file's key. Metadata-driven first,
    deterministic fallback second."""
    cur.execute(
        f"""
        SELECT BRONZE_TABLE, STAGE_NAME, STAGE_SUBPATH, PIPELINE_NAME, FILE_FORMAT
        FROM {cfg.CONTROL_SCHEMA}.FILE_INGEST_CONFIG
        WHERE ACTIVE_FLAG = TRUE
          AND %(key)s LIKE STAGE_SUBPATH || '%%'
        ORDER BY LENGTH(STAGE_SUBPATH) DESC
        LIMIT 1
        """,
        {"key": object_key},
    )
    row = cur.fetchone()
    if row:
        return {
            "bronze_table": row[0],
            "stage_name": row[1],
            "stage_subpath": row[2],
            "pipeline_name": row[3],
            "file_format": row[4],
        }

    dataset = cfg.derive_dataset_from_key(object_key)
    if not dataset:
        return None
    log.warning("No FILE_INGEST_CONFIG row for %s; using derived dataset '%s'",
                object_key, dataset)
    return {
        "bronze_table": f"BRONZE.{dataset.upper()}_RAW",
        "stage_name": "CONTROL.BRONZE_STAGE",
        "stage_subpath": f"{cfg.WATCHED_PREFIX}{dataset}/",
        "pipeline_name": f"LOAD_{dataset.upper()}",
        "file_format": "CONTROL.CSV_FILE_FORMAT",
    }


def copy_into_bronze(cur, mapping: dict, object_key: str) -> int:
    """Load only the newly-arrived file into the Bronze raw table.

    The external stage URL ends at `.../<WATCHED_PREFIX>` (e.g. s3://bucket/bronze/),
    so a path inside the stage is the object key with that prefix removed:
        bronze/customer/file.csv  ->  customer/file.csv
    """
    prefix = cfg.WATCHED_PREFIX  # e.g. "bronze/"
    stage_relative = object_key[len(prefix):] if object_key.startswith(prefix) else object_key

    sql = (
        f"COPY INTO {mapping['bronze_table']} "
        f"FROM @{mapping['stage_name']} "
        f"FILES = (%(file)s) "
        f"FILE_FORMAT = (FORMAT_NAME = {mapping['file_format']}) "
        f"ON_ERROR = 'ABORT_STATEMENT'"
    )
    log.info("COPY INTO %s FILES=('%s')", mapping["bronze_table"], stage_relative)
    cur.execute(sql, {"file": stage_relative})
    rows = cur.fetchall()
    # COPY returns one row per file: status, rows_parsed, rows_loaded, ...
    loaded = 0
    for r in rows:
        try:
            loaded += int(r[3])  # rows_loaded column
        except (IndexError, TypeError, ValueError):
            pass
    return loaded


def run_pipeline(cur, pipeline_name: str) -> str:
    """Trigger Bronze -> Silver via the framework's stored procedure."""
    log.info("CALL SP_LOAD_PIPELINE('%s')", pipeline_name)
    cur.execute(
        f"CALL {cfg.CONTROL_SCHEMA}.SP_LOAD_PIPELINE(%(p)s)",
        {"p": pipeline_name},
    )
    result = cur.fetchone()
    return result[0] if result else "NO_RESULT"


def ingest(object_key: str) -> dict:
    """End-to-end ingest for a single S3 object key. Returns a result dict."""
    ctx = connect()
    try:
        cur = ctx.cursor()
        mapping = resolve_mapping(cur, object_key)
        if not mapping:
            return {"status": "SKIPPED", "reason": "no mapping", "key": object_key}

        if cfg.SNOWFLAKE_BRONZE_STAGE:
            mapping["stage_name"] = cfg.SNOWFLAKE_BRONZE_STAGE

        bronze_rows = copy_into_bronze(cur, mapping, object_key)
        pipeline_result = run_pipeline(cur, mapping["pipeline_name"])

        status = "FAILED" if pipeline_result.upper().startswith("FAILED") else "SUCCESS"
        return {
            "status": status,
            "key": object_key,
            "bronze_table": mapping["bronze_table"],
            "bronze_rows_loaded": bronze_rows,
            "pipeline_name": mapping["pipeline_name"],
            "pipeline_result": pipeline_result,
            "database": cfg.SNOWFLAKE_DATABASE,
        }
    finally:
        ctx.close()
