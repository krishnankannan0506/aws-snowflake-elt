terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
  default_tags {
    tags = {
  Account = "aws-snowflake-elt"
    }
  }
}

module "elt" {
  source = "../../modules/elt_environment"

  environment = "dev"
  name_prefix = "krish-demo"
  aws_region  = var.aws_region

  lambda_package_path = var.lambda_package_path

  snowflake_account    = var.snowflake_account
  snowflake_user       = var.snowflake_user
  snowflake_role       = var.snowflake_role
  snowflake_warehouse  = var.snowflake_warehouse
  snowflake_database   = "ELT_DEMO_DEV"
  snowflake_secret_arn = var.snowflake_secret_arn

  # Fill these after the first apply + DESC INTEGRATION (see README).
  snowflake_storage_aws_iam_user_arn = var.snowflake_storage_aws_iam_user_arn
  snowflake_storage_external_id      = var.snowflake_storage_external_id

  notification_email = var.notification_email
  snowflake_bronze_stage = "CONTROL.BRONZE_STAGE"
}

output "bucket_name"                { value = module.elt.bucket_name }
output "lambda_name"                { value = module.elt.lambda_name }
output "sns_topic_arn"              { value = module.elt.sns_topic_arn }
output "snowflake_storage_role_arn" { value = module.elt.snowflake_storage_role_arn }
