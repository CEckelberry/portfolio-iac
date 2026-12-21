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

variable "db_instance" {
  type        = string
  description = "Shared Cloud SQL instance (managed in ../main.tf) that holds the fouryearsout database"
  default     = "portfolio-db"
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

# ── App settings (api/src/accounts, pricing, reviews) ────────────────────────

variable "mail_from" {
  type        = string
  description = "Sender for sign-in emails. Empty = app default (Four Years Out <hello@fouryearsout.org>)."
  default     = ""
}

variable "mail_provider" {
  type        = string
  description = "log | resend | postmark. Empty = app picks whichever key is mounted."
  default     = ""
}

variable "paywall" {
  type        = string
  description = "\"off\" opens everything (e.g. during beta). Empty = paywall on (app default)."
  default     = ""
}

variable "founding_cap" {
  type        = number
  description = "Founding-member slots. Null = app default."
  default     = null
}

variable "reviews_premoderate" {
  type        = bool
  description = "New reviews wait as pending until approved"
  default     = false
}

variable "polar_server" {
  type        = string
  description = "sandbox while testing checkout; production when live"
  default     = "sandbox"
}

variable "polar_products" {
  type        = map(string)
  description = "Polar product IDs: keys founding, yearly, lifetime. Payments stay off until founding is set."
  default     = {}
}

variable "extra_dns_records" {
  type = list(object({
    name    = string # relative to the domain, "" for apex, e.g. "send" or "resend._domainkey"
    type    = string
    ttl     = optional(number, 3600)
    rrdatas = list(string)
  }))
  description = "Records your mail provider asks for (Resend: MX + SPF TXT on send., DKIM TXT on resend._domainkey)."
  default     = []
}

variable "sign_in_providers" {
  type        = list(string)
  description = "Social sign-in providers to mount secrets for: google, linkedin, apple. Add one only after all its fyo-<provider>-* secrets exist and fyo-api can read them."
  default     = ["google", "linkedin", "apple"]

  validation {
    condition     = alltrue([for p in var.sign_in_providers : contains(["google", "linkedin", "apple"], p)])
    error_message = "sign_in_providers can only contain google, linkedin, apple."
  }
}

variable "admin_emails" {
  type        = list(string)
  description = "Emails allowed into /admin (FYO_ADMIN_EMAILS). Empty = nobody."
  default     = []
}
