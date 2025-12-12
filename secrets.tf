# Generate random passwords
resource "random_password" "mysql" {
  length  = 32
  special = false
}

resource "random_password" "mysql_root" {
  length  = 32
  special = false
}

resource "random_password" "postgres" {
  length  = 32
  special = false
}

resource "random_password" "umami_secret" {
  length  = 64
  special = false
}

resource "random_password" "cache_webhook_secret" {
  length  = 32
  special = false
}

# Store passwords in SSM
resource "aws_ssm_parameter" "ghost_mysql_password" {
  name   = "/ghost/mysql_password"
  type   = "SecureString"
  value  = random_password.mysql.result
  key_id = var.kms_key_id
}

resource "aws_ssm_parameter" "ghost_mysql_root_password" {
  name   = "/ghost/mysql_root_password"
  type   = "SecureString"
  value  = random_password.mysql_root.result
  key_id = var.kms_key_id
}

resource "aws_ssm_parameter" "ghost_postgres_password" {
  name   = "/ghost/postgres_password"
  type   = "SecureString"
  value  = random_password.postgres.result
  key_id = var.kms_key_id
}

resource "aws_ssm_parameter" "ghost_umami_secret" {
  name   = "/ghost/umami_secret"
  type   = "SecureString"
  value  = random_password.umami_secret.result
  key_id = var.kms_key_id
}

resource "aws_ssm_parameter" "tunnel_token" {
  name  = "/ghost/tunnel_token"
  type  = "SecureString"
  value = data.cloudflare_zero_trust_tunnel_cloudflared_token.main.token
  key_id = var.kms_key_id
}

resource "aws_ssm_parameter" "cloudflare_account_id" {
  name  = "/ghost/cloudflare_account_id"
  type  = "SecureString"
  value = var.cloudflare_account_id
  key_id = var.kms_key_id
}




