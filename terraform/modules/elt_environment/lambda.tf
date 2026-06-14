# demo-<env>-notification-lambda : the ingest orchestrator.
resource "aws_cloudwatch_log_group" "ingest" {
  name              = "/aws/lambda/${local.prefix}-notification-lambda"
  retention_in_days = 30
  tags              = local.tags
}

resource "aws_lambda_function" "ingest" {
  function_name = "${local.prefix}-notification-lambda"
  role          = aws_iam_role.lambda.arn
  handler       = "handler.handler"
  runtime       = var.lambda_runtime
  timeout       = var.lambda_timeout
  memory_size   = var.lambda_memory_mb

  filename         = var.lambda_package_path
  source_code_hash = filebase64sha256(var.lambda_package_path)

  environment {
    variables = {
      ENVIRONMENT             = var.environment
      WATCHED_PREFIX          = var.watched_prefix
      SNS_TOPIC_ARN           = aws_sns_topic.notifications.arn
      SNOWFLAKE_ACCOUNT       = var.snowflake_account
      SNOWFLAKE_USER          = var.snowflake_user
      SNOWFLAKE_ROLE          = var.snowflake_role
      SNOWFLAKE_WAREHOUSE     = var.snowflake_warehouse
      SNOWFLAKE_DATABASE      = var.snowflake_database
      SNOWFLAKE_SECRET_ID     = var.snowflake_secret_arn
      SNOWFLAKE_CONTROL_SCHEMA = "CONTROL"
      SNOWFLAKE_BRONZE_STAGE   = var.snowflake_bronze_stage
    }
  }

  depends_on = [aws_cloudwatch_log_group.ingest]
  tags       = local.tags
}

resource "aws_lambda_permission" "allow_s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.ingest.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.data_lake.arn
}
