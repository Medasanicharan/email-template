# ─────────────────────────────────────────────────────────────
# CloudWatch Log Group  -  Lambda writes all logs here
# View: AWS Console -> CloudWatch -> Log Groups
# ─────────────────────────────────────────────────────────────

resource "aws_cloudwatch_log_group" "lambda_logs" {
  name              = "/aws/lambda/email-automation-sender"
  retention_in_days = 30
  tags              = { Name = "email-automation-lambda-logs" }
}
