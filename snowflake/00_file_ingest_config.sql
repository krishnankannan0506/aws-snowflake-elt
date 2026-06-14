-- =====================================================================
-- CONTROL.FILE_INGEST_CONFIG
-- Drives the Lambda end-to-end: maps an incoming S3 key prefix to the
-- Bronze table to COPY into, the external stage to read from, and the
-- metadata-driven pipeline (LOAD_CONFIG.PIPELINE_NAME) to run afterwards.
--
-- Onboarding a new dataset = one INSERT here + the matching LOAD_CONFIG /
-- COLUMN_MAPPING rows the existing framework already uses. No Lambda redeploy.
-- =====================================================================
USE DATABASE IDENTIFIER($SF_DATABASE);   -- e.g. SALES_DWH_DEV (set via -D or session)
USE SCHEMA CONTROL;

CREATE TABLE IF NOT EXISTS FILE_INGEST_CONFIG (
    STAGE_SUBPATH   STRING        NOT NULL,   -- S3 key prefix to match, e.g. 'bronze/customer/'
    BRONZE_TABLE    STRING        NOT NULL,   -- e.g. 'BRONZE.CUSTOMER_RAW'
    STAGE_NAME      STRING        NOT NULL,   -- e.g. 'CONTROL.BRONZE_STAGE'
    PIPELINE_NAME   STRING        NOT NULL,   -- e.g. 'LOAD_CUSTOMER' (must exist in LOAD_CONFIG)
    FILE_FORMAT     STRING        NOT NULL DEFAULT 'CONTROL.CSV_FILE_FORMAT',
    ACTIVE_FLAG     BOOLEAN       NOT NULL DEFAULT TRUE,
    CREATED_AT      TIMESTAMP_NTZ NOT NULL DEFAULT CURRENT_TIMESTAMP()
);

MERGE INTO FILE_INGEST_CONFIG t
USING (
    SELECT 'bronze/customer/'            AS STAGE_SUBPATH, 'BRONZE.CUSTOMER_RAW'            AS BRONZE_TABLE, 'CONTROL.BRONZE_STAGE' AS STAGE_NAME, 'LOAD_CUSTOMER'     AS PIPELINE_NAME
    UNION ALL SELECT 'bronze/product/',            'BRONZE.PRODUCT_RAW',            'CONTROL.BRONZE_STAGE', 'LOAD_PRODUCT'
    UNION ALL SELECT 'bronze/sales_order_detail/', 'BRONZE.SALES_ORDER_DETAIL_RAW', 'CONTROL.BRONZE_STAGE', 'LOAD_SALES_DETAIL'
    UNION ALL SELECT 'bronze/sales_order_header/', 'BRONZE.SALES_ORDER_HEADER_RAW', 'CONTROL.BRONZE_STAGE', 'LOAD_SALES_HEADER'
) s
ON t.STAGE_SUBPATH = s.STAGE_SUBPATH
WHEN NOT MATCHED THEN INSERT (STAGE_SUBPATH, BRONZE_TABLE, STAGE_NAME, PIPELINE_NAME)
    VALUES (s.STAGE_SUBPATH, s.BRONZE_TABLE, s.STAGE_NAME, s.PIPELINE_NAME);

SELECT * FROM FILE_INGEST_CONFIG;
