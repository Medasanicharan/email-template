variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "us-east-1"
}

variable "sender_email" {
  description = "Gmail address used to send emails"
  type        = string
}

variable "gmail_app_password" {
  description = "Gmail App Password (16 chars) - stored encrypted in SSM, never in code"
  type        = string
  sensitive   = true
}

variable "sheet_url" {
  description = <<-EOT
    Google Sheet CSV export URL.
    In Google Sheets: File -> Share -> Publish to web -> Entire Document -> CSV -> Publish
    Use the URL that looks like: https://docs.google.com/spreadsheets/d/e/XXXXX/pub?output=csv
  EOT
  type        = string
}

variable "sheet_update_webhook_url" {
  description = "Apps Script webhook URL - marks sent_status=true + last_sent_at after each send"
  type        = string
  default     = ""
}

variable "s3_bucket_name" {
  description = "Globally unique S3 bucket name for resume + template storage"
  type        = string
}

variable "resume_filename" {
  description = "PDF resume filename - must exist in project root before terraform apply"
  type        = string
  default     = "DevOps_Resume.pdf"
}
