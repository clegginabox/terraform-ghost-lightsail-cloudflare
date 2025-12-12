# Store the Credentials in AWS SSM
resource "aws_ssm_parameter" "r2_access_key" {
  name   = "/ghost/r2_access_key"
  type   = "SecureString"
  value  = var.r2_access_key
  key_id = var.kms_key_id
}

resource "aws_ssm_parameter" "r2_secret_key" {
  name   = "/ghost/r2_secret_key"
  type   = "SecureString"
  value  = var.r2_secret_key
  key_id = var.kms_key_id
}

# Create the Bucket
resource "cloudflare_r2_bucket" "media" {
  account_id = var.cloudflare_account_id
  name       = "${replace(var.ghost_domain, ".", "-")}-media"
  location   = "WEUR" # Western Europe
}

# Bind the Custom Domain to the Bucket (Required by Cloudflare)
resource "cloudflare_r2_custom_domain" "media_domain" {
  account_id  = var.cloudflare_account_id
  bucket_name = cloudflare_r2_bucket.media.name
  domain      = "media.${var.ghost_domain}"
  zone_id     = var.cloudflare_zone_id
  enabled     = true
}
