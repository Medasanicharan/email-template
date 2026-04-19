# ─────────────────────────────────────────────────────────────
# Lambda Function  -  email sender
# Cold start: ~1 second. No EC2 boot delay.
# ─────────────────────────────────────────────────────────────

data "archive_file" "lambda_zip" {
  type        = "zip"
  source_dir  = "${path.module}/../lambda"
  output_path = "${path.module}/../lambda_package.zip"
}

resource "aws_lambda_function" "email_sender" {
  function_name    = "email-automation-sender"
  description      = "Sends one resume email per invocation - triggered by Terraform or EventBridge Scheduler"
  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256
  role             = aws_iam_role.lambda_email.arn
  handler          = "send_resume.lambda_handler"
  runtime          = "python3.12"
  timeout          = 120
  memory_size      = 256

  depends_on = [
    aws_iam_role_policy.lambda_logs,
    aws_iam_role_policy.lambda_s3,
    aws_iam_role_policy.lambda_ssm,
    aws_cloudwatch_log_group.lambda_logs,
    aws_ssm_parameter.gmail_password,
    aws_ssm_parameter.sender_email,
    aws_ssm_parameter.s3_bucket,
    aws_ssm_parameter.resume_key,
    aws_s3_object.resume,
    aws_s3_object.email_template,
  ]

  tags = { Name = "email-automation-sender" }
}

# Allow EventBridge Scheduler to invoke Lambda
# source_arn intentionally omitted - wildcard account ARNs are not supported
# Security is enforced by the scheduler's IAM role which can only invoke this Lambda
resource "aws_lambda_permission" "allow_scheduler" {
  statement_id  = "AllowEventBridgeScheduler"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.email_sender.function_name
  principal     = "scheduler.amazonaws.com"
}
