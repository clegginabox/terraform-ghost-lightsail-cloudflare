output "private_key" {
  value     = aws_lightsail_key_pair.ghost.private_key
  sensitive = true
}

output "cloudflare_webhook_secret" {
  value     = random_password.cache_webhook_secret
  sensitive = true
}
