"""
S3 ObjectCreated -> Snowflake ingest Lambda (demo-<env>-notification-lambda).

For each record in the S3 event:
  * run the Bronze COPY INTO + Bronze->Silver pipeline (snowflake_loader.ingest)
  * publish the result to the env's SNS topic (demo-<env>-notification-topic)

Returns a batch-item-failure response so partial failures are retried by S3/SQS
semantics where applicable, while successful records are not re-processed.
"""
import json
import logging
import urllib.parse

import boto3

import config as cfg
import snowflake_loader

logging.getLogger().setLevel(logging.INFO)
log = logging.getLogger()

_sns = boto3.client("sns")


def _publish(result: dict) -> None:
    status = result.get("status", "UNKNOWN")
    subject = f"[{cfg.ENVIRONMENT.upper()}] Snowflake ingest {status}: {result.get('key', '')}"[:100]
    _sns.publish(
        TopicArn=cfg.SNS_TOPIC_ARN,
        Subject=subject,
        Message=json.dumps(result, indent=2, default=str),
        MessageAttributes={
            "environment": {"DataType": "String", "StringValue": cfg.ENVIRONMENT},
            "status": {"DataType": "String", "StringValue": status},
        },
    )


def _records(event: dict):
    """Yield (bucket, key) from either a direct S3 event or an SNS/SQS-wrapped one."""
    for record in event.get("Records", []):
        body = record
        if "body" in record:  # SQS envelope
            body = json.loads(record["body"])
        if "Sns" in body:     # SNS envelope
            body = json.loads(body["Sns"]["Message"])
        for s3rec in body.get("Records", [body]):
            s3 = s3rec.get("s3")
            if not s3:
                continue
            bucket = s3["bucket"]["name"]
            key = urllib.parse.unquote_plus(s3["object"]["key"])
            yield bucket, key


def handler(event, context):
    failures = []
    for bucket, key in _records(event):
        if not key.startswith(cfg.WATCHED_PREFIX):
            log.info("Ignoring %s (outside watched prefix %s)", key, cfg.WATCHED_PREFIX)
            continue
        try:
            result = snowflake_loader.ingest(key)
            log.info("Ingest result: %s", json.dumps(result, default=str))
            _publish(result)
            if result.get("status") == "FAILED":
                failures.append(key)
        except Exception as exc:  # noqa: BLE001
            log.exception("Ingest crashed for %s", key)
            err = {"status": "ERROR", "key": key, "error": str(exc),
                   "environment": cfg.ENVIRONMENT}
            try:
                _publish(err)
            except Exception:  # noqa: BLE001
                log.exception("Failed to publish error to SNS")
            failures.append(key)

    return {
        "batchItemFailures": [{"itemIdentifier": k} for k in failures]
    }
