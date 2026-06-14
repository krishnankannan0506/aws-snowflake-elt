output "bucket_name" {
  value = aws_s3_bucket.data_lake.bucket
}

output "bucket_arn" {
  value = aws_s3_bucket.data_lake.arn
}

output "lambda_name" {
  value = aws_lambda_function.ingest.function_name
}

output "lambda_arn" {
  value = aws_lambda_function.ingest.arn
}

output "sns_topic_arn" {
  value = aws_sns_topic.notifications.arn
}

output "snowflake_storage_role_arn" {
  description = "Use this as STORAGE_AWS_ROLE_ARN in CREATE STORAGE INTEGRATION"
  value       = aws_iam_role.snowflake_storage.arn
}
