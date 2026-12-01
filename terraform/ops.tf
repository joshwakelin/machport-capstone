variable "alert_email" {
  description = "Email address that sends and receives alerts and the daily report"
  type        = string
}

resource "aws_iam_user" "ops" {
  name = "machport-ops"
}

resource "aws_iam_user_policy" "ops" {
  name = "machport-ops"
  user = aws_iam_user.ops.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["s3:ListBucket", "s3:GetBucketLocation"], Resource = aws_s3_bucket.backups.arn },
      { Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"], Resource = "${aws_s3_bucket.backups.arn}/*" },
      { Effect = "Allow", Action = ["ses:SendRawEmail", "ses:SendEmail"], Resource = "*" },
    ]
  })
}

resource "aws_iam_access_key" "ops" {
  user = aws_iam_user.ops.name
}

resource "aws_sesv2_email_identity" "alerts" {
  email_identity = var.alert_email
}

output "ops_key_id" {
  value = aws_iam_access_key.ops.id
}

output "ops_secret" {
  value     = aws_iam_access_key.ops.secret
  sensitive = true
}

output "ops_smtp_password" {
  value     = aws_iam_access_key.ops.ses_smtp_password_v4
  sensitive = true
}

output "alert_email" {
  value = var.alert_email
}
