# Verify the Domain
resource "aws_ses_domain_identity" "ghost" {
  domain = var.ghost_domain
}

# Verify DKIM
resource "aws_ses_domain_dkim" "ghost" {
  domain = aws_ses_domain_identity.ghost.domain
}

resource "aws_ses_email_identity" "admin" {
  email = var.admin_email
}

# Add DNS Records for Verification & DKIM
resource "cloudflare_dns_record" "ses_verification" {
  zone_id = var.cloudflare_zone_id
  name    = "_amazonses"
  content = aws_ses_domain_identity.ghost.verification_token
  type    = "TXT"
  proxied = false
  ttl     = 60
}

resource "cloudflare_dns_record" "dkim" {
  count   = 3
  zone_id = var.cloudflare_zone_id
  name    = "${element(aws_ses_domain_dkim.ghost.dkim_tokens, count.index)}._domainkey"
  content = "${element(aws_ses_domain_dkim.ghost.dkim_tokens, count.index)}.dkim.amazonses.com"
  type    = "CNAME"
  proxied = false
  ttl     = 60
}

# Create the User
resource "aws_iam_user" "smtp_user" {
  #checkov:skip=CKV_AWS_273:Service account requires IAM user with access keys
  name = "ghost-ses-smtp-user"
}

# Create a Group
resource "aws_iam_group" "smtp_group" {
  name = "ghost-ses-smtp-group"
}

# Add the User to the Group
resource "aws_iam_user_group_membership" "smtp_user_membership" {
  user = aws_iam_user.smtp_user.name

  groups = [
    aws_iam_group.smtp_group.name,
  ]
}

# Create the Policy
resource "aws_iam_policy" "smtp_policy" {
  name        = "ghost-ses-smtp-policy"
  description = "Allows sending email via SES only for the authenticated domain"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "ses:SendRawEmail"
        Resource = aws_ses_domain_identity.ghost.arn
      }
    ]
  })
}

# Attach the Policy to the Group
resource "aws_iam_group_policy_attachment" "smtp_policy_attach" {
  group      = aws_iam_group.smtp_group.name
  policy_arn = aws_iam_policy.smtp_policy.arn
}

# Generate Credentials
resource "aws_iam_access_key" "smtp_key" {
  user = aws_iam_user.smtp_user.name
}

# Store SMTP Password in SSM
resource "aws_ssm_parameter" "smtp_password" {
  name   = "/ghost/mail_password"
  type   = "SecureString"
  value  = aws_iam_access_key.smtp_key.ses_smtp_password_v4
  key_id = var.kms_key_id
}

resource "aws_ssm_parameter" "smtp_user" {
  name   = "/ghost/mail_user"
  type   = "SecureString"
  value  = aws_iam_access_key.smtp_key.id
  key_id = var.kms_key_id
}
