# Do NOT cache the Ghost Admin panel
resource "cloudflare_page_rule" "ghost_admin" {
  zone_id  = var.cloudflare_zone_id
  target   = "*${var.ghost_domain}/ghost/*"
  priority = 1

  actions = {
    cache_level         = "bypass"
    disable_apps        = true
    disable_performance = true
  }
}

# Do NOT cache preview links
resource "cloudflare_page_rule" "ghost_preview" {
  zone_id  = var.cloudflare_zone_id
  target   = "*${var.ghost_domain}/p/*"
  priority = 2

  actions = {
    cache_level = "bypass"
  }
}

# Cache everything else
resource "cloudflare_page_rule" "ghost_frontend" {
  zone_id  = var.cloudflare_zone_id
  target   = "*${var.ghost_domain}/*"
  priority = 3

  actions = {
    cache_level = "cache_everything"

    edge_cache_ttl = 2419200
    browser_cache_ttl = 3600 # 1 hour
  }
}

resource "cloudflare_workers_script" "purge_cache" {
  account_id  = var.cloudflare_account_id
  script_name = "ghost-purge-cache"
  main_module = "purge-worker.js"
  content     = file("${path.module}/purge-worker.js")

  compatibility_date  = "2024-01-01"
  compatibility_flags = ["nodejs_compat"]

  bindings = [
    {
      name = "ZONE_ID"
      text = var.cloudflare_zone_id
      type = "plain_text"
    },
    {
      name = "WEBHOOK_SECRET"
      text = var.cloudflare_cache_purge_token
      type = "secret_text"
    },
    {
      name = "CF_API_TOKEN"
      text = var.cloudflare_cache_purge_token
      type = "secret_text"
    }
  ]
}

resource "cloudflare_workers_route" "purge_cache" {
  zone_id = var.cloudflare_zone_id
  pattern = "${var.ghost_domain}/webhooks/purge-cache*"
  script = cloudflare_workers_script.purge_cache.script_name
}
