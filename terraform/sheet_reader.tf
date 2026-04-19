# ═════════════════════════════════════════════════════════════
# Google Sheet Reader + Per-HR Email Scheduling
# ═════════════════════════════════════════════════════════════
#
# CASE 1 - scheduled_time is EMPTY:
#   -> invoke Lambda immediately during terraform apply
#
# CASE 2 - scheduled_time filled (YYYY-MM-DDTHH:MM:SS IST):
#   -> create EventBridge Scheduler via AWS CLI (outside Terraform state)
#   -> survives terraform destroy
#   -> fires Lambda at exact IST time, then auto-deletes
#
# GOOGLE SHEET COLUMNS:
#   name | email | scheduled_time | company | sent_status | last_sent_at | force_resend
# ═════════════════════════════════════════════════════════════

data "http" "google_sheet" {
  url = var.sheet_url
  request_headers = { Accept = "text/csv" }
  lifecycle {
    postcondition {
      condition     = self.status_code == 200
      error_message = "Cannot fetch Google Sheet CSV (HTTP ${self.status_code}). Publish via File -> Share -> Publish to web -> CSV."
    }
  }
}

locals {
  raw_rows = csvdecode(data.http.google_sheet.response_body)

  normalized_rows = [
    for row in local.raw_rows : {
      name           = trimspace(try(row.name, ""))
      email          = lower(trimspace(try(row.email, "")))
      company        = trimspace(try(row.company, ""))
      sent_status    = lower(trimspace(try(row.sent_status, "false"))) == "true"
      force_resend   = lower(trimspace(try(row.force_resend, "false"))) == "true"
      scheduled_time = trimspace(try(row.scheduled_time, ""))
      last_sent_at   = trimspace(try(row.last_sent_at, ""))
    }
  ]

  eligible_rows = [
    for row in local.normalized_rows : row
    if (row.name != "" && row.email != "" && row.company != "" && (!row.sent_status || row.force_resend))
  ]

  immediate_rows = [for row in local.eligible_rows : row if row.scheduled_time == ""]
  scheduled_rows = [for row in local.eligible_rows : row if row.scheduled_time != ""]

  immediate_map = {
    for row in local.immediate_rows :
    replace(replace(replace(row.email, "@", "_at_"), ".", "_"), "+", "_") => row
  }

  scheduled_map = {
    for row in local.scheduled_rows :
    replace(replace(replace(row.email, "@", "_at_"), ".", "_"), "+", "_") => row
  }

  # IST -> UTC: subtract 330 minutes
  scheduled_map_utc = {
    for key, row in local.scheduled_map : key => merge(row, {
      utc_expr = format(
        "at(%04d-%02d-%02dT%02d:%02d:00)",
        tonumber(substr(row.scheduled_time, 0, 4)),
        tonumber(substr(row.scheduled_time, 5, 2)),
        tonumber(substr(row.scheduled_time, 8, 2)) + ((tonumber(substr(row.scheduled_time, 11, 2)) * 60 + tonumber(substr(row.scheduled_time, 14, 2)) - 330) < 0 ? -1 : 0),
        floor(((tonumber(substr(row.scheduled_time, 11, 2)) * 60 + tonumber(substr(row.scheduled_time, 14, 2)) - 330) < 0 ? (tonumber(substr(row.scheduled_time, 11, 2)) * 60 + tonumber(substr(row.scheduled_time, 14, 2)) - 330 + 1440) : (tonumber(substr(row.scheduled_time, 11, 2)) * 60 + tonumber(substr(row.scheduled_time, 14, 2)) - 330)) / 60),
        ((tonumber(substr(row.scheduled_time, 11, 2)) * 60 + tonumber(substr(row.scheduled_time, 14, 2)) - 330) < 0 ? (tonumber(substr(row.scheduled_time, 11, 2)) * 60 + tonumber(substr(row.scheduled_time, 14, 2)) - 330 + 1440) : (tonumber(substr(row.scheduled_time, 11, 2)) * 60 + tonumber(substr(row.scheduled_time, 14, 2)) - 330)) % 60,
      )
    })
  }
}

resource "terraform_data" "sheet_validation" {
  lifecycle {
    precondition {
      condition = alltrue([
        contains(keys(try(local.raw_rows[0], {})), "name"),
        contains(keys(try(local.raw_rows[0], {})), "email"),
        contains(keys(try(local.raw_rows[0], {})), "company"),
        contains(keys(try(local.raw_rows[0], {})), "sent_status"),
        contains(keys(try(local.raw_rows[0], {})), "force_resend"),
        contains(keys(try(local.raw_rows[0], {})), "scheduled_time"),
      ])
      error_message = "Sheet must have columns: name, email, company, sent_status, force_resend, scheduled_time"
    }
  }
}

# ── CASE 1: Immediate - invoke Lambda now ────────────────────

resource "aws_lambda_invocation" "immediate_per_hr" {
  for_each      = local.immediate_map
  function_name = aws_lambda_function.email_sender.function_name
  input = jsonencode({
    email   = each.value.email
    name    = each.value.name
    company = each.value.company
  })
  triggers = { row_hash = sha1(jsonencode(each.value)) }
  depends_on = [terraform_data.sheet_validation, aws_lambda_function.email_sender]
}

# ── CASE 2: Scheduled - AWS CLI creates scheduler outside Terraform state ──
#
# WHY: aws_scheduler_schedule is Terraform-managed -> destroy deletes it.
#      null_resource + local-exec creates it via CLI -> outside state ->
#      terraform destroy cannot see or delete it.
#      Scheduler fires at IST time, then auto-deletes (action-after-completion DELETE).
#
# FIX for Windows: entire aws CLI command is ONE LINE - no ^ continuation,
# no \n, no heredoc. This is the only reliable way on Windows cmd.

resource "null_resource" "scheduled_per_hr" {
  for_each = local.scheduled_map_utc

  triggers = {
    scheduled_time = each.value.scheduled_time
    utc_expr       = each.value.utc_expr
    row_hash       = sha1(jsonencode(each.value))
    lambda_arn     = aws_lambda_function.email_sender.arn
    scheduler_arn  = aws_iam_role.scheduler.arn
  }

  # Step 1: Delete old scheduler if exists (handles time changes)
  provisioner "local-exec" {
    when       = create
    interpreter = ["cmd", "/C"]
    command    = "aws scheduler delete-schedule --name email-send-${each.key} --region ${var.aws_region} 2>NUL & exit 0"
  }

  # Step 2: Create scheduler via CLI - SINGLE LINE command (Windows compatible)
  provisioner "local-exec" {
    when        = create
    interpreter = ["cmd", "/C"]
    command     = "aws scheduler create-schedule --name email-send-${each.key} --schedule-expression ${each.value.utc_expr} --schedule-expression-timezone UTC --action-after-completion DELETE --state ENABLED --flexible-time-window Mode=OFF --target {\"Arn\":\"${aws_lambda_function.email_sender.arn}\",\"RoleArn\":\"${aws_iam_role.scheduler.arn}\",\"Input\":\"{\\\"email\\\":\\\"${each.value.email}\\\",\\\"name\\\":\\\"${each.value.name}\\\",\\\"company\\\":\\\"${each.value.company}\\\"}\",\"RetryPolicy\":{\"MaximumRetryAttempts\":2,\"MaximumEventAgeInSeconds\":300}} --region ${var.aws_region}"
  }

  depends_on = [
    terraform_data.sheet_validation,
    aws_iam_role_policy.scheduler_invoke_lambda,
    aws_lambda_function.email_sender,
    aws_lambda_permission.allow_scheduler,
  ]
}

# ── Outputs ───────────────────────────────────────────────────

output "immediate_rows_to_send" {
  description = "HRs emailed immediately (no scheduled_time)"
  value = [
    for _, row in local.immediate_map :
    "${row.name} <${row.email}> @ ${row.company}  [IMMEDIATE]"
  ]
}

output "scheduled_rows_to_create" {
  description = "HRs scheduled via EventBridge (survives terraform destroy)"
  value = [
    for _, row in local.scheduled_map_utc :
    "${row.name} <${row.email}> @ ${row.company}  ->  ${row.scheduled_time} IST  (${row.utc_expr} UTC)"
  ]
}

output "skipped_rows" {
  description = "HRs skipped (sent_status=true, force_resend=false)"
  value = [
    for row in local.normalized_rows :
    "${row.name} <${row.email}> @ ${row.company}  [SKIPPED - last sent: ${row.last_sent_at != "" ? row.last_sent_at : "never"}]"
    if row.sent_status && !row.force_resend
  ]
}
