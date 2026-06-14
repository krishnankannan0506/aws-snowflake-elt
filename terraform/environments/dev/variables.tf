variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "lambda_package_path" {
  type    = string
  default = "../../../lambda/dist/lambda_package.zip"
}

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

variable "snowflake_secret_arn" {
  type = string
}

variable "notification_email" {
  type    = string
  default = ""
}

variable "snowflake_storage_aws_iam_user_arn" {
  type    = string
  default = ""
}

variable "snowflake_storage_external_id" {
  type    = string
  default = ""
}
