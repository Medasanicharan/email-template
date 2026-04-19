# ─────────────────────────────────────────────────────────────
# S3 Bucket  -  stores resume PDF + email template
# Lambda reads these at runtime via IAM role (no public access)
# ─────────────────────────────────────────────────────────────

resource "aws_s3_bucket" "assets" {
  bucket        = var.s3_bucket_name
  force_destroy = true
  tags          = { Name = "email-automation-assets" }
}

resource "aws_s3_bucket_public_access_block" "assets" {
  bucket                  = aws_s3_bucket.assets.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "assets" {
  bucket = aws_s3_bucket.assets.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "assets" {
  bucket = aws_s3_bucket.assets.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

# ── Upload local files to S3 on every apply ──────────────────

resource "aws_s3_object" "resume" {
  bucket       = aws_s3_bucket.assets.id
  key          = "assets/${var.resume_filename}"
  source       = "${path.module}/../${var.resume_filename}"
  content_type = "application/pdf"
  etag         = filemd5("${path.module}/../${var.resume_filename}")
}

resource "aws_s3_object" "email_template" {
  bucket       = aws_s3_bucket.assets.id
  key          = "assets/email_template.html"
  source       = "${path.module}/../email_template.html"
  content_type = "text/html"
  etag         = filemd5("${path.module}/../email_template.html")
}
