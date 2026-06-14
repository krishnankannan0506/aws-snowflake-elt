-- =====================================================================
-- Per-environment storage integration + external stage, pointing at the
-- Terraform-provisioned demo-<env>-bucket. This adapts the upstream repo's
-- sql/00_setup/storage_integration.sql + stages.sql to the ITAX demo buckets.
--
-- Run once per environment. Replace the two placeholders:
--   <ENV>            -> dev | qa | prod
--   <STORAGE_ROLE_ARN> -> Terraform output `snowflake_storage_role_arn`
--                         (arn:aws:iam::<acct>:role/demo-<env>-snowflake-storage-role)
--
-- After CREATE INTEGRATION, run:  DESC INTEGRATION S3_INT_<ENV>;
-- and feed STORAGE_AWS_IAM_USER_ARN + STORAGE_AWS_EXTERNAL_ID back into the
-- Terraform vars (snowflake_storage_aws_iam_user_arn / _external_id), re-apply.
-- =====================================================================

CREATE STORAGE INTEGRATION IF NOT EXISTS S3_INT_<ENV>
    TYPE = EXTERNAL_STAGE
    STORAGE_PROVIDER = S3
    ENABLED = TRUE
    STORAGE_AWS_ROLE_ARN = '<STORAGE_ROLE_ARN>'
    STORAGE_ALLOWED_LOCATIONS = ('s3://demo-<env>-bucket/bronze/', 's3://demo-<env>-bucket/metadata/');

DESC INTEGRATION S3_INT_<ENV>;

-- --- Stages -----------------------------------------------------------
USE DATABASE SALES_DWH_<ENV_UPPER>;   -- e.g. SALES_DWH_DEV
USE SCHEMA CONTROL;

-- File format (same definition as upstream repo)
CREATE FILE FORMAT IF NOT EXISTS CSV_FILE_FORMAT
    TYPE = CSV
    SKIP_HEADER = 1
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    NULL_IF = ('NULL', 'null', '');

CREATE OR REPLACE STAGE BRONZE_STAGE
    URL = 's3://demo-<env>-bucket/bronze/'
    STORAGE_INTEGRATION = S3_INT_<ENV>
    FILE_FORMAT = CSV_FILE_FORMAT;

CREATE OR REPLACE STAGE METADATA_STAGE
    URL = 's3://demo-<env>-bucket/metadata/'
    STORAGE_INTEGRATION = S3_INT_<ENV>
    FILE_FORMAT = CSV_FILE_FORMAT;

LIST @BRONZE_STAGE;
LIST @METADATA_STAGE;
