# ─────────────────────────────────────────────────────────────
# IAM  -  least-privilege roles for Lambda and Scheduler
# ─────────────────────────────────────────────────────────────

# ── Lambda execution role ────────────────────────────────────

resource "aws_iam_role" "lambda_email" {
  name = "email-automation-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = { Name = "email-automation-lambda-role" }
}

resource "aws_iam_role_policy" "lambda_s3" {
  name = "email-automation-lambda-s3"
  role = aws_iam_role.lambda_email.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ListBucket"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = [aws_s3_bucket.assets.arn]
      },
      {
        Sid      = "ReadObjects"
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${aws_s3_bucket.assets.arn}/*"]
      }
    ]
  })
}

resource "aws_iam_role_policy" "lambda_ssm" {
  name = "email-automation-lambda-ssm"
  role = aws_iam_role.lambda_email.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadParams"
        Effect = "Allow"
        Action = ["ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath"]
        Resource = ["arn:aws:ssm:${var.aws_region}:*:parameter/email-automation/*"]
      },
      {
        Sid      = "DecryptSecureStrings"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = ["*"]
      }
    ]
  })
}

resource "aws_iam_role_policy" "lambda_logs" {
  name = "email-automation-lambda-logs"
  role = aws_iam_role.lambda_email.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = ["arn:aws:logs:${var.aws_region}:*:log-group:/aws/lambda/email-automation-sender:*"]
    }]
  })
}

# ── EventBridge Scheduler role ───────────────────────────────

resource "aws_iam_role" "scheduler" {
  name = "email-automation-scheduler-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "scheduler.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = { Name = "email-automation-scheduler-role" }
}

resource "aws_iam_role_policy" "scheduler_invoke_lambda" {
  name = "email-automation-scheduler-invoke"
  role = aws_iam_role.scheduler.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["lambda:InvokeFunction"]
      Resource = [aws_lambda_function.email_sender.arn]
    }]
  })
}
