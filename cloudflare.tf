# Force HTTPS for all visitors
resource "cloudflare_zone_setting" "always_use_https" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "always_use_https"
  value      = "on"
}

resource "cloudflare_zone_setting" "automatic_https_rewrites" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "automatic_https_rewrites"
  value      = "on"
}

resource "cloudflare_zone_setting" "ssl" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "ssl"
  value      = "strict"
}

# Bot Fight Mode - challenges obvious bots
resource "cloudflare_bot_management" "ghost" {
  zone_id    = var.cloudflare_zone_id
  fight_mode = true
  enable_js  = true
}

# Disable rocket loader
resource "cloudflare_zone_setting" "rocket_loader" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "rocket_loader"
  value      = "off"
}

# Security settings
resource "cloudflare_zone_setting" "security_level" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "security_level"
  value      = "medium" # low, medium, high, under_attack
}

resource "cloudflare_zone_setting" "challenge_ttl" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "challenge_ttl"
  value      = "1800" # 30 mins
}

resource "cloudflare_zone_setting" "browser_check" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "browser_check"
  value      = "on"
}

# Email obfuscation (hides emails from scrapers)
resource "cloudflare_zone_setting" "email_obfuscation" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "email_obfuscation"
  value      = "on"
}

# Hotlink protection (stop image leeching)
resource "cloudflare_zone_setting" "hotlink_protection" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "hotlink_protection"
  value      = "on"
}

# Some simple WAF rules
resource "cloudflare_ruleset" "waf" {
  zone_id = var.cloudflare_zone_id
  name    = "Custom WAF rules"
  kind    = "zone"
  phase   = "http_request_firewall_custom"

  rules = [
    {
      action      = "block"
      expression  = <<-EOT
              (http.request.uri.path contains "/.aws") or
              (http.request.uri.path contains "/.env") or
              (http.request.uri.path contains "/.git") or
              (http.request.uri.path contains "/config.php") or
              (http.request.uri.path contains "/phpinfo") or
              (http.request.uri.path contains "/phpmyadmin") or
              (http.request.uri.path contains "/wp-admin") or
              (http.request.uri.path contains "/wp-blog-header.php") or
              (http.request.uri.path contains "/wp-config") or
              (http.request.uri.path contains "/wp-content.php") or
              (http.request.uri.path contains "/xmlrpc.php")
            EOT
      description = "Block common attack paths"
      enabled     = true
    },
    {
      action      = "challenge"
      expression  = <<-EOT
              (http.user_agent contains "sqlmap") or
              (http.user_agent contains "nikto") or
              (http.user_agent contains "nmap") or
              (http.user_agent contains "masscan") or
              (http.user_agent contains "zgrab") or
              (http.user_agent contains "python-requests") or
              (http.user_agent contains "Go-http-client") or
              (http.user_agent contains "curl/") or
              (http.user_agent eq "")
            EOT
      description = "Challenge security scanners"
      enabled     = true
    }
  ]
}
