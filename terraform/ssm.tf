# ─────────────────────────────────────────────────────────────
# SSM Parameter Store  -  all secrets and config
# Lambda fetches these at runtime - nothing sensitive in code
# ─────────────────────────────────────────────────────────────

resource "aws_ssm_parameter" "gmail_password" {
  name        = "/email-automation/gmail-app-password"
  description = "Gmail App Password - encrypted at rest with KMS"
  type        = "SecureString"
  value       = var.gmail_app_password
  overwrite   = true
  tags        = { Name = "email-automation-gmail-password" }
}

resource "aws_ssm_parameter" "sender_email" {
  name      = "/email-automation/sender-email"
  type      = "String"
  value     = var.sender_email
  overwrite = true
  tags      = { Name = "email-automation-sender-email" }
}

resource "aws_ssm_parameter" "webhook_url" {
  name      = "/email-automation/sheet-update-webhook-url"
  type      = "String"
  value     = var.sheet_update_webhook_url
  overwrite = true
  tags      = { Name = "email-automation-webhook-url" }
}

resource "aws_ssm_parameter" "s3_bucket" {
  name      = "/email-automation/s3-bucket"
  type      = "String"
  value     = aws_s3_bucket.assets.id
  overwrite = true
  tags      = { Name = "email-automation-s3-bucket" }
}

resource "aws_ssm_parameter" "resume_key" {
  name      = "/email-automation/resume-key"
  type      = "String"
  value     = "assets/${var.resume_filename}"
  overwrite = true
  tags      = { Name = "email-automation-resume-key" }
}
