variable "aws_region" {
  type    = string
  default = "eu-west-2"
}

variable "cloudflare_account_id" {
  description = "Cloudflare Account ID"
  type        = string
  sensitive   = true
}

variable "cloudflare_api_token" {
  description = "Cloudflare API token"
  type        = string
  sensitive   = true
}

variable "cloudflare_zone_id" {
  description = "Cloudflare Zone ID"
  type        = string
  sensitive   = true
}

variable "cloudflare_cache_purge_token" {
  description = "API token for cache purge (Zone:Cache Purge:Purge)"
  type        = string
  sensitive   = true
}

variable "r2_access_key" {
  description = "Cloudflare R2 access key"
  type        = string
  sensitive   = true
}

variable "r2_secret_key" {
  description = "Cloudflare R2 secret key"
  type        = string
  sensitive   = true
}

variable "admin_email" {
  description = "Admin email address - used for Cloudflare"
  type        = string
}

variable "instance_size" {
  description = "Lightsail instance bundle"
  type        = string
  default     = "small_3_0"
}

variable "ghost_domain" {
  description = "Domain for Ghost blog"
  type        = string
}

variable "umami_domain" {
  description = "Domain for Umami"
  type        = string
}

variable "kms_key_id" {
  description = "KMS key ID for SSM parameter encryption"
  type        = string
}

variable "s3_kms_key_id" {
  description = "KMS key ID for S3 bucket encryption"
  type        = string
}
