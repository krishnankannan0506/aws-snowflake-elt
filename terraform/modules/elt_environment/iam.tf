# =============================================================================
# Lambda execution role
# =============================================================================
data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  name               = "${local.prefix}-notification-lambda-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
  tags               = local.tags
}

resource "aws_iam_role_policy_attachment" "lambda_basic" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

data "aws_iam_policy_document" "lambda_inline" {
  statement {
    sid     = "ReadLandingBucket"
    actions = ["s3:GetObject", "s3:ListBucket"]
    resources = [
      aws_s3_bucket.data_lake.arn,
      "${aws_s3_bucket.data_lake.arn}/*",
    ]
  }
  statement {
    sid       = "PublishNotifications"
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.notifications.arn]
  }
  statement {
    sid       = "ReadSnowflakeSecret"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [var.snowflake_secret_arn]
  }
  statement {
    sid       = "DecryptBucketKms"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "lambda_inline" {
  name   = "${local.prefix}-lambda-inline"
  role   = aws_iam_role.lambda.id
  policy = data.aws_iam_policy_document.lambda_inline.json
}

# =============================================================================
# Snowflake storage-integration role  (Snowflake assumes this to read S3)
# Referenced by STORAGE_AWS_ROLE_ARN in the CREATE STORAGE INTEGRATION statement.
#
# Two-phase apply:
#   1. First apply with the two snowflake_storage_* vars empty -> role is created
#      with a self-referential trust placeholder. Create the storage integration
#      in Snowflake pointing at this role's ARN, then DESC INTEGRATION to read
#      STORAGE_AWS_IAM_USER_ARN + STORAGE_AWS_EXTERNAL_ID.
#   2. Set those two vars and re-apply to lock the trust policy down.
# =============================================================================
data "aws_iam_policy_document" "snowflake_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type = "AWS"
      identifiers = [
        var.snowflake_storage_aws_iam_user_arn != "" ?
        var.snowflake_storage_aws_iam_user_arn :
        data.aws_caller_identity.current.arn
      ]
    }
    dynamic "condition" {
      for_each = var.snowflake_storage_external_id == "" ? [] : [1]
      content {
        test     = "StringEquals"
        variable = "sts:ExternalId"
        values   = [var.snowflake_storage_external_id]
      }
    }
  }
}

resource "aws_iam_role" "snowflake_storage" {
  name               = "${local.prefix}-snowflake-storage-role"
  assume_role_policy = data.aws_iam_policy_document.snowflake_assume.json
  tags               = local.tags
}

data "aws_iam_policy_document" "snowflake_storage" {
  statement {
    sid     = "SnowflakeStageReadWrite"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:ListBucket",
      "s3:GetBucketLocation",
    ]
    resources = [
      aws_s3_bucket.data_lake.arn,
      "${aws_s3_bucket.data_lake.arn}/*",
    ]
  }
}

resource "aws_iam_role_policy" "snowflake_storage" {
  name   = "${local.prefix}-snowflake-storage-policy"
  role   = aws_iam_role.snowflake_storage.id
  policy = data.aws_iam_policy_document.snowflake_storage.json
}
