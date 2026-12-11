variable "project_id" {
  type    = string
  default = "exalted-kit-496514-s1"
}

variable "project_number" {
  type    = string
  default = "651289856798"
}

variable "region" {
  type    = string
  default = "us-west1"
}

variable "domain" {
  type        = string
  description = "Apex domain (no trailing dot). www redirects here."
  default     = "fouryearsout.org"
}

variable "wif_pool_name" {
  type        = string
  description = "Full WIF pool resource name from _bootstrap"
  default     = "projects/651289856798/locations/global/workloadIdentityPools/github-pool"
}

variable "registry_url" {
  type        = string
  description = "Shared Artifact Registry repo. Images live under <registry_url>/fouryearsout/{web,api}."
  default     = "us-west1-docker.pkg.dev/exalted-kit-496514-s1/portfolio"
}

# ── Images ───────────────────────────────────────────────────────────────────
# First apply runs Google's hello container (no image needs to exist yet).
# After the first CI deploy, set these to real images, e.g.
#   web_image = "us-west1-docker.pkg.dev/exalted-kit-496514-s1/portfolio/fouryearsout/web:<sha>"

variable "web_image" {
  type    = string
  default = "us-docker.pkg.dev/cloudrun/container/hello"
}

variable "api_image" {
  type    = string
  default = "us-docker.pkg.dev/cloudrun/container/hello"
}

# ── Sizing / cost dials ──────────────────────────────────────────────────────

variable "web_min_instances" {
  type        = number
  description = "1 keeps a warm instance (no cold starts for visitors or Googlebot), about $10/month idle"
  default     = 1
}

variable "api_min_instances" {
  type        = number
  description = "1 keeps the in-memory data snapshot loaded, about $13/month idle"
  default     = 1
}

variable "web_max_instances" {
  type    = number
  default = 20
}

variable "api_max_instances" {
  type    = number
  default = 10
}

variable "api_memory" {
  type        = string
  description = "The API holds the full Scorecard snapshot in memory"
  default     = "1Gi"
}

variable "db_tier" {
  type        = string
  description = "db-f1-micro (~$9/mo), db-g1-small (~$26/mo), db-custom-1-3840 (~$50/mo, SLA-covered)"
  default     = "db-g1-small"
}

variable "db_high_availability" {
  type        = bool
  description = "REGIONAL standby (doubles DB cost). Turn on once there are paying users."
  default     = false
}

variable "enable_valkey" {
  type        = bool
  description = "Memorystore for Valkey + VPC. Off at launch: public data is already in API memory and the CDN caches pages."
  default     = false
}

variable "waf_preview" {
  type        = bool
  description = "true = Cloud Armor WAF rules only log. Flip to false after a week of clean logs."
  default     = true
}

variable "rate_limit_per_minute" {
  type        = number
  description = "Requests per minute per IP that reach Cloud Run (CDN hits don't count) before 429s"
  default     = 300
}

variable "lb_log_sample_rate" {
  type    = number
  default = 1.0
}

variable "monthly_budget_usd" {
  type    = number
  default = 100
}

variable "billing_account" {
  type    = string
  default = "01D7AF-A6A7EA-9B1DF6"
}

variable "alert_email" {
  type    = string
  default = "cole.eckelberry@gmail.com"
}

variable "mounted_secrets" {
  type        = list(string)
  description = <<-EOT
    App secrets to expose to the API as env vars. Cloud Run refuses to deploy a
    revision that references a secret with no version, so add a name here only
    after `gcloud secrets versions add <name>` has given it a value.
    Choices: keys of local.app_secrets in main.tf.
  EOT
  default     = []
}
