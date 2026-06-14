variable "environment" {
  description = "Environment short name: dev | qa | prod"
  type        = string
}

variable "name_prefix" {
  description = "Resource name prefix (the 'demo' in demo-dev-bucket)"
  type        = string
  default     = "demo"
}

variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "tags" {
  type    = map(string)
  default = {}
}

# ---- Lambda packaging ----------------------------------------------------------
variable "lambda_package_path" {
  description = "Path to the built lambda_package.zip (from lambda/build.sh)"
  type        = string
}

variable "lambda_runtime" {
  type    = string
  default = "python3.12"
}

variable "lambda_timeout" {
  type    = number
  default = 120
}

variable "lambda_memory_mb" {
  type    = number
  default = 512
}

variable "watched_prefix" {
  description = "Only S3 keys under this prefix trigger ingest"
  type        = string
  default     = "bronze/"
}

# ---- Snowflake connection (non-secret) -----------------------------------------
variable "snowflake_account" {
  type = string
}

variable "snowflake_user" {
  type = string
}

variable "snowflake_role" {
  type    = string
  default = "SYSADMIN"
}

variable "snowflake_warehouse" {
  type = string
}

variable "snowflake_database" {
  description = "Per-env database, e.g. SALES_DWH_DEV"
  type        = string
}

# Secrets Manager secret holding the PEM private key (JSON: {private_key, passphrase})
variable "snowflake_secret_arn" {
  type = string
}

# ---- Snowflake storage-integration trust (filled in after the 1st apply) --------
# Get these from `DESC INTEGRATION <name>` after creating the storage integration:
#   STORAGE_AWS_IAM_USER_ARN  and  STORAGE_AWS_EXTERNAL_ID
variable "snowflake_storage_aws_iam_user_arn" {
  type    = string
  default = ""
}

variable "snowflake_storage_external_id" {
  type    = string
  default = ""
}

# Optional: an email to subscribe to the SNS topic for human notifications
variable "notification_email" {
  type    = string
  default = ""
}

variable "snowflake_bronze_stage" {
  description = "Per-environment Snowflake stage name"
  type        = string
  default     = "CONTROL.BRONZE_STAGE"
}
