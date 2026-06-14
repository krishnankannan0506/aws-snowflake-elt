# ITAX Snowflake metadata-driven ELT — S3 → Lambda → SNS + Snowflake load

Terraform + Lambda that wire the **S3 → Lambda → SNS** pattern from the ITAX
Sandbox diagram into the
[snowflake-metadata-driven-elt](https://github.com/Ganasai-Palakurthi/snowflake-metadata-driven-elt)
framework. A file landing in a bucket triggers a Lambda that loads it into the
Snowflake **Bronze** layer and runs the metadata-driven **Bronze → Silver**
pipeline, then publishes the result to SNS.

```
                 user uploads file
                        │
            s3://demo-<env>-bucket/bronze/<dataset>/file.csv
                        │  (s3:ObjectCreated, prefix=bronze/)
                        ▼
        demo-<env>-notification-lambda  ── reads CONTROL.FILE_INGEST_CONFIG
                        │                   (metadata: prefix → table/stage/pipeline)
                        ├─ 1. COPY INTO BRONZE.<DATASET>_RAW  (only the new file)
                        ├─ 2. CALL CONTROL.SP_LOAD_PIPELINE('LOAD_<DATASET>')  → SILVER
                        │      writes CONTROL.PIPELINE_RUN_LOG (audit)
                        ▼
        demo-<env>-notification-topic (SNS)  → email / SQS / etc.
```

Three identical, isolated environments are provisioned from one reusable module:
**dev → `SALES_DWH_DEV`**, **qa → `SALES_DWH_QA`**, **prod → `SALES_DWH_PROD`**.

## Layout

```
terraform/
  modules/elt_environment/   reusable per-env stack: S3, SNS, Lambda, IAM, Snowflake storage role
  environments/{dev,qa,prod}/  one stack each (own state, own SALES_DWH_<ENV> db)
lambda/
  src/handler.py             S3 event → ingest → SNS
  src/snowflake_loader.py    connect (key-pair), resolve metadata, COPY INTO, CALL SP_LOAD_PIPELINE
  src/config.py              env vars + prefix→dataset fallback
  requirements.txt           snowflake-connector-python, cryptography
  build.sh                   builds dist/lambda_package.zip (manylinux wheels)
snowflake/
  00_file_ingest_config.sql  CONTROL.FILE_INGEST_CONFIG (+ seed) — makes the Lambda metadata-driven
  01_storage_and_stages.sql  per-env storage integration + BRONZE/METADATA stages on demo-<env>-bucket
```

## How it fits the upstream framework

The framework already does `S3 → external stage → COPY INTO Bronze → SP_LOAD_PIPELINE → Silver`,
driven by `LOAD_CONFIG` / `COLUMN_MAPPING`, with `PIPELINE_RUN_LOG` for audit. This repo adds the
**event trigger** in front of it. The Lambda doesn't hard-code datasets: it reads
`CONTROL.FILE_INGEST_CONFIG` to map an arriving key to (Bronze table, stage, pipeline). If the table
is unreachable it falls back to deriving the dataset from the path (`bronze/customer/…` → `LOAD_CUSTOMER`).

## Prerequisites

- An AWS account (the "ITAX Sandbox") and AWS credentials with permission to create S3/Lambda/SNS/IAM.
- A Snowflake account with the upstream framework deployed per environment (schemas, Bronze/Silver
  tables, `LOAD_CONFIG`, `COLUMN_MAPPING`, `SP_LOAD_PIPELINE`). Database names: `SALES_DWH_DEV/QA/PROD`.
- A Snowflake service user with **key-pair (JWT)** auth. Store the PEM private key in AWS Secrets
  Manager as JSON: `{"private_key": "-----BEGIN PRIVATE KEY-----\n…", "passphrase": "optional"}`.
- A Terraform remote-state bucket + DynamoDB lock table (edit `backend.tf` with their names).

## Deploy (per environment — example: dev)

1. **Build the Lambda package** (Docker or pip with `--platform` support):
   ```bash
   cd lambda && ./build.sh          # produces lambda/dist/lambda_package.zip
   ```

2. **Fill in `terraform/environments/dev/terraform.tfvars`** — Snowflake account/user/warehouse,
   the Secrets Manager ARN, optional notification email. Leave the two `snowflake_storage_*`
   values empty for now.

3. **First apply** (creates bucket, Lambda, SNS, and the Snowflake storage IAM role):
   ```bash
   cd terraform/environments/dev
   terraform init
   terraform apply
   ```
   Note the output `snowflake_storage_role_arn`.

4. **Create the Snowflake storage integration + stages.** Edit `snowflake/01_storage_and_stages.sql`,
   replacing `<ENV>`→`dev`, `<ENV_UPPER>`→`DEV`, and `<STORAGE_ROLE_ARN>` with the role ARN from step 3,
   then run it. Run `DESC INTEGRATION S3_INT_DEV;` and copy `STORAGE_AWS_IAM_USER_ARN` and
   `STORAGE_AWS_EXTERNAL_ID`.

5. **Lock the role trust.** Put those two values into `terraform.tfvars`
   (`snowflake_storage_aws_iam_user_arn`, `snowflake_storage_external_id`) and `terraform apply`
   again. Now Snowflake — and only Snowflake, scoped by external ID — can assume the role.

6. **Load ingest metadata** into Snowflake:
   ```bash
   snow sql -D "SF_DATABASE=SALES_DWH_DEV" -f snowflake/00_file_ingest_config.sql
   ```

7. **Test:** upload a CSV to `s3://demo-dev-bucket/bronze/customer/customer_test.csv`. Watch the
   Lambda's CloudWatch logs, the SNS notification, and `CONTROL.PIPELINE_RUN_LOG` for the run record.

Repeat for `qa` and `prod`.

## Onboarding a new dataset (no code change)

1. Add the Bronze/Silver tables + `LOAD_CONFIG` / `COLUMN_MAPPING` rows (upstream framework).
2. `INSERT` one row into `CONTROL.FILE_INGEST_CONFIG` mapping the new `bronze/<dataset>/` prefix
   to its Bronze table and `LOAD_<DATASET>` pipeline.
3. Drop files under that prefix — the existing Lambda handles them.

## Notes & alternatives

- **Idempotency:** the Lambda loads only the file that triggered it (`COPY … FILES=(…)`); Snowflake's
  COPY load history skips files already loaded, so retries/redeliveries don't double-load.
- **Auth:** key-pair (JWT) with the PEM kept in Secrets Manager — nothing secret in Terraform state
  or Lambda env vars. The Lambda role can read only that one secret.
- **Snowpipe alternative:** if you'd rather Snowflake auto-ingest (S3 → event → Snowpipe) instead of
  a Lambda orchestrator, that removes the Lambda but loses the "publish to SNS + immediately run
  Bronze→Silver" step the diagram shows. The Lambda approach keeps the pipeline kickoff and
  notification in one place. Easy to switch later — the stage/integration objects are the same.
- **Security:** buckets are private + KMS-encrypted + versioned; SNS publish is restricted to the
  account; least-privilege IAM throughout.
