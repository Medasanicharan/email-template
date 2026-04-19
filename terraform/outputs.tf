output "lambda_function_name" {
  description = "Lambda function name"
  value       = aws_lambda_function.email_sender.function_name
}

output "s3_bucket" {
  description = "S3 bucket storing resume + template"
  value       = aws_s3_bucket.assets.id
}

output "cloudwatch_logs_url" {
  description = "View Lambda execution logs in AWS Console"
  value       = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#logsV2:log-groups/log-group/%2Faws%2Flambda%2Femail-automation-sender"
}
