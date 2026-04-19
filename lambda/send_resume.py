#!/usr/bin/env python3
"""
send_resume.py  -  Lambda Handler
===================================
Triggered by:
  - aws_lambda_invocation  : immediate send during terraform apply
  - EventBridge Scheduler  : scheduled send at per-HR IST time

Event payload per invocation:
  { "email": "hr@company.com", "name": "Charan", "company": "TCS" }

Flow:
  1. Read HR details from EventBridge event
  2. Fetch Gmail credentials + config from SSM Parameter Store
  3. Load resume PDF + HTML template from S3
  4. Send personalised HTML email with resume attached
  5. Update Google Sheet row via Apps Script webhook
     (sets sent_status=true, last_sent_at=IST timestamp)
"""

import json
import logging
import os
import smtplib
import urllib.error
import urllib.request
from datetime import datetime, timezone, timedelta
from email.message import EmailMessage
from typing import Dict, Optional

import boto3

# ── Logging ──────────────────────────────────────────────────
log = logging.getLogger()
log.setLevel(logging.INFO)
for handler in log.handlers:
    handler.setFormatter(logging.Formatter(
        fmt="%(asctime)s  %(levelname)-8s  %(message)s",
        datefmt="%Y-%m-%d %H:%M:%S",
    ))

# ── IST timezone ─────────────────────────────────────────────
IST = timezone(timedelta(hours=5, minutes=30))


def ist_now_str() -> str:
    return datetime.now(IST).strftime("%Y-%m-%d %H:%M:%S")


# ─────────────────────────────────────────────────────────────
# SSM  -  fetch all /email-automation/* params
# ─────────────────────────────────────────────────────────────

def fetch_ssm_params() -> Dict[str, str]:
    region = os.environ.get("AWS_REGION", "us-east-1")
    ssm = boto3.client("ssm", region_name=region)

    params: Dict[str, str] = {}
    next_token: Optional[str] = None

    while True:
        kwargs: dict = {
            "Path": "/email-automation/",
            "WithDecryption": True,
            "Recursive": False,
        }
        if next_token:
            kwargs["NextToken"] = next_token

        response = ssm.get_parameters_by_path(**kwargs)
        for param in response.get("Parameters", []):
            key = param["Name"].split("/")[-1]
            params[key] = param["Value"]

        next_token = response.get("NextToken")
        if not next_token:
            break

    log.info("Fetched %d SSM parameter(s)", len(params))
    return params


# ─────────────────────────────────────────────────────────────
# S3  -  load assets
# ─────────────────────────────────────────────────────────────

def load_from_s3(bucket: str, key: str) -> bytes:
    s3 = boto3.client("s3")
    response = s3.get_object(Bucket=bucket, Key=key)
    data = response["Body"].read()
    log.info("Loaded s3://%s/%s  (%d bytes)", bucket, key, len(data))
    return data


# ─────────────────────────────────────────────────────────────
# Google Sheet webhook  -  mark row as sent
# ─────────────────────────────────────────────────────────────

def mark_sent_via_webhook(webhook_url: str, email: str) -> None:
    if not webhook_url:
        log.warning("No webhook URL configured - sheet will not be updated")
        return

    payload = json.dumps({
        "email":   email,
        "sent_at": ist_now_str(),
    }).encode("utf-8")

    req = urllib.request.Request(
        webhook_url,
        data=payload,
        headers={"Content-Type": "application/json"},
        method="POST",
    )

    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            log.info("Sheet updated for %s  (HTTP %d)", email, resp.status)
    except urllib.error.HTTPError as exc:
        log.warning("Webhook HTTP error for %s: %d", email, exc.code)
    except Exception as exc:
        log.warning("Webhook failed for %s: %s", email, str(exc))


# ─────────────────────────────────────────────────────────────
# Email sender  -  send one personalised email
# ─────────────────────────────────────────────────────────────

def send_one_email(
    sender_email:    str,
    sender_password: str,
    recipient_email: str,
    recipient_name:  str,
    company:         str,
    template:        str,
    pdf_bytes:       bytes,
    resume_filename: str,
) -> None:
    msg = EmailMessage()
    html_content = template.format(name=recipient_name, company=company)

    msg["Subject"] = f"Application for DevOps Engineer Role at {company}"
    msg["From"]    = sender_email
    msg["To"]      = recipient_email

    # Plain-text fallback
    msg.set_content(
        f"Hi {recipient_name},\n\n"
        "Please view this email in HTML format to see the full message.\n\n"
        "Best regards,\nDivya"
    )

    # HTML version
    msg.add_alternative(html_content, subtype="html")

    # Resume attachment
    msg.add_attachment(
        pdf_bytes,
        maintype="application",
        subtype="pdf",
        filename=resume_filename,
    )

    with smtplib.SMTP_SSL("smtp.gmail.com", 465, timeout=30) as server:
        server.login(sender_email, sender_password)
        server.send_message(msg)

    log.info("Email sent to %s  (%s)", recipient_email, company)


# ─────────────────────────────────────────────────────────────
# Lambda handler  -  entry point
# ─────────────────────────────────────────────────────────────

def lambda_handler(event, context):
    log.info("=" * 60)
    log.info("Email Job  -  %s IST", ist_now_str())
    log.info("Event: %s", json.dumps(event))
    log.info("=" * 60)

    # 1. Extract HR details from event
    recipient_email = str(event.get("email", "")).strip().lower()
    recipient_name  = str(event.get("name",  "")).strip()
    company         = str(event.get("company", "")).strip()

    if not recipient_email or not recipient_name or not company:
        raise ValueError(
            f"Missing required fields in event. "
            f"Got: email='{recipient_email}' name='{recipient_name}' company='{company}'"
        )

    log.info("Recipient: %s  (%s)", recipient_email, company)

    # 2. Fetch config from SSM
    params = fetch_ssm_params()

    sender_email    = params.get("sender-email",       "").strip()
    sender_password = params.get("gmail-app-password", "").strip()
    webhook_url     = params.get("sheet-update-webhook-url", "").strip()
    s3_bucket       = params.get("s3-bucket",   "").strip()
    resume_key      = params.get("resume-key",  "").strip()

    if not sender_email or not sender_password:
        raise ValueError("sender-email or gmail-app-password missing from SSM")
    if not s3_bucket or not resume_key:
        raise ValueError("s3-bucket or resume-key missing from SSM")

    # 3. Load assets from S3
    pdf_bytes       = load_from_s3(s3_bucket, resume_key)
    resume_filename = resume_key.split("/")[-1]
    template        = load_from_s3(s3_bucket, "assets/email_template.html").decode("utf-8")

    # 4. Send email
    send_one_email(
        sender_email    = sender_email,
        sender_password = sender_password,
        recipient_email = recipient_email,
        recipient_name  = recipient_name,
        company         = company,
        template        = template,
        pdf_bytes       = pdf_bytes,
        resume_filename = resume_filename,
    )

    # 5. Update Google Sheet
    mark_sent_via_webhook(webhook_url, recipient_email)

    return {
        "statusCode": 200,
        "body": json.dumps({
            "sent_to": recipient_email,
            "company": company,
            "sent_at": ist_now_str(),
        }),
    }
