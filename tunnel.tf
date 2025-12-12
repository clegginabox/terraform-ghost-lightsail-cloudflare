resource "random_password" "tunnel_secret" {
  length  = 32
  special = true
}

resource "cloudflare_zero_trust_tunnel_cloudflared" "main" {
  account_id    = var.cloudflare_account_id
  name          = "ghost-server-tunnel"
  tunnel_secret = base64sha256(random_password.tunnel_secret.result)
  config_src    = "cloudflare"
}

data "cloudflare_zero_trust_tunnel_cloudflared_token" "main" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.main.id
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "main" {
  account_id = var.cloudflare_account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.main.id

  config = {
    ingress = [
      # Ghost Blog
      {
        hostname = var.ghost_domain
        service  = "http://ghost:2368"
        origin_request = {
          http_host_header = var.ghost_domain
        }
      },
      # www.Ghost Blog
      {
        hostname = "www.${var.ghost_domain}"
        service  = "http://ghost:2368"
        origin_request = {
          http_host_header = var.ghost_domain
        }
      },
      # Umami Analytics
      {
        hostname = var.umami_domain
        service  = "http://umami:3000"
      },
      # Catch-All
      {
        service = "http_status:404"
      }
    ]
  }
}

# Ghost Root (@)
resource "cloudflare_dns_record" "ghost_tunnel" {
  zone_id = var.cloudflare_zone_id
  name    = "@"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.main.id}.cfargotunnel.com"
  type    = "CNAME"
  proxied = true
  ttl     = 1
}

# Ghost WWW
resource "cloudflare_dns_record" "ghost_www_tunnel" {
  zone_id = var.cloudflare_zone_id
  name    = "www"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.main.id}.cfargotunnel.com"
  type    = "CNAME"
  proxied = true
  ttl     = 1
}

# Umami Subdomain
resource "cloudflare_dns_record" "umami_tunnel" {
  zone_id = var.cloudflare_zone_id
  name    = "umami"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.main.id}.cfargotunnel.com"
  type    = "CNAME"
  proxied = true
  ttl     = 1
}

resource "cloudflare_zero_trust_access_application" "umami" {
  zone_id          = var.cloudflare_zone_id
  name             = "Umami Analytics"
  domain           = var.umami_domain
  type             = "self_hosted"
  session_duration = "24h"

  app_launcher_visible = true

  policies = [
    {
      name       = "Allow Admin"
      decision   = "allow"
      precedence = 1

      include = [
        {
          email = {
            email = var.admin_email
          }
        }
      ]
    }
  ]
}

# Separate bypass for public endpoints
resource "cloudflare_zero_trust_access_application" "umami_public" {
  zone_id = var.cloudflare_zone_id
  name    = "Umami Tracking"
  domain  = "${var.umami_domain}/script.js"
  type    = "self_hosted"

  policies = [
    {
      name       = "Public"
      decision   = "bypass"
      precedence = 1

      include = [
        { everyone = {} }
      ]
    }
  ]
}

resource "cloudflare_zero_trust_access_application" "umami_api" {
  zone_id = var.cloudflare_zone_id
  name    = "Umami API"
  domain  = "${var.umami_domain}/api/send"
  type    = "self_hosted"

  policies = [
    {
      name       = "Public"
      decision   = "bypass"
      precedence = 1

      include = [
        { everyone = {} }
      ]
    }
  ]
}

resource "cloudflare_zero_trust_access_application" "ghost_admin" {
  zone_id          = var.cloudflare_zone_id
  name             = "Ghost Admin"
  domain           = "${var.ghost_domain}/ghost/*"
  type             = "self_hosted"
  session_duration = "24h"

  app_launcher_visible = true

  policies = [
    {
      name       = "Allow Admin"
      decision   = "allow"
      precedence = 1

      include = [
        {
          email = {
            email = var.admin_email
          }
        }
      ]
    }
  ]
}

