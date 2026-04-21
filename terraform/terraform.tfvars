# ─────────────────────────────────────────────────────────────
# YOUR VALUES - fill these in before running terraform apply
# DO NOT commit this file to Git (already in .gitignore)
# ─────────────────────────────────────────────────────────────

aws_region = "us-east-1"

sender_email       = "medasanicharan66@gmail.com"
gmail_app_password = "dyyfqhzdghtjjxgk"

# Google Sheet: File -> Share -> Publish to web -> Entire Document -> CSV -> Publish
sheet_url = "https://docs.google.com/spreadsheets/d/e/2PACX-1vTDXQZjk1bNwWFG_Nv6po2n5SPd2stZNK24TqlSAWjvvQFtRoTVdbCr8niz9-EeR5wiPUjk_uLlYk0d/pub?output=csv"

# Apps Script webhook (marks sent_status + last_sent_at in sheet after each send)
sheet_update_webhook_url = "https://script.google.com/macros/s/AKfycbyIdpJ3WKMfFciolcWWWEVUFWfWZF4HPDQFWKTFoNRgwdcNVCNClZ_egjFnY3OKbm6e7A/exec"

# S3 bucket - must be globally unique across all AWS accounts
s3_bucket_name = "email-automation-assets-charan-2026"

resume_filename = "DevOps_Resume.pdf"
