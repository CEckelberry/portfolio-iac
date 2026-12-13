terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }

  backend "gcs" {
    bucket = "coleeckelberry-tfstate"
    prefix = "portfolio/state"
  }
}

provider "google" {
  project               = var.project_id
  region                = var.region
  user_project_override = true
  billing_project       = var.project_id
}

# ── Artifact Registry ────────────────────────────────────────────────────────

module "registry" {
  source = "./modules/artifact-registry"

  project_id    = var.project_id
  location      = var.region
  repository_id = "portfolio"
  description   = "Container images for cole-eckelberry.com (web + api)"
}

# ── Service accounts for Cloud Run services ──────────────────────────────────

resource "google_service_account" "web" {
  project      = var.project_id
  account_id   = "portfolio-web"
  display_name = "Portfolio web (Cloud Run)"
}

resource "google_service_account" "api" {
  project      = var.project_id
  account_id   = "portfolio-api"
  display_name = "Portfolio API (Cloud Run)"
}

# API SA needs to read secrets.
resource "google_project_iam_member" "api_secret_accessor" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.api.email}"
}

# ── Cloud Run: web frontend ──────────────────────────────────────────────────

module "web" {
  source = "./modules/cloud-run-service"

  project_id    = var.project_id
  location      = var.region
  name          = "portfolio-web"
  image         = "${module.registry.registry_url}/web:${var.web_image_tag}"
  port          = 3000
  memory        = "256Mi"
  cpu           = "1000m"
  min_instances = 0
  max_instances = 3

  health_check_path     = "/"
  service_account_email = google_service_account.web.email
  allow_unauthenticated = true

  env_vars = {
    PUBLIC_API_BASE_URL = "https://api.${var.domain}"
    API_URL             = "https://api.${var.domain}"
    NODE_ENV            = "production"
  }
}

# ── Cloud Run: Go API ────────────────────────────────────────────────────────

module "api" {
  source = "./modules/cloud-run-service"

  project_id    = var.project_id
  location      = var.region
  name          = "portfolio-api"
  image         = "${module.registry.registry_url}/api:${var.api_image_tag}"
  port          = 8080
  memory        = "256Mi"
  cpu           = "1000m"
  min_instances = 0
  max_instances = 3

  health_check_path     = "/api/health"
  service_account_email = google_service_account.api.email
  allow_unauthenticated = true

  env_vars = {
    ENVIRONMENT = "staging"
    DOMAIN      = var.domain
  }
}

# ── Workload Identity for cole-resume-website deploys ────────────────────────

module "portfolio_deployer" {
  source = "./modules/workload-identity"

  project_id         = var.project_id
  service_account_id = "portfolio-deployer"
  display_name       = "portfolio-deployer (GitHub Actions)"
  github_repo        = "CEckelberry/cole-resume-website"
  wif_pool_name      = var.wif_pool_name

  roles = [
    "roles/run.developer",
    "roles/artifactregistry.writer",
    "roles/iam.serviceAccountUser", # needed to act as the Cloud Run SAs
  ]
}

# Allow the deployer to act as the web and api Cloud Run service accounts.
resource "google_service_account_iam_member" "deployer_impersonate_web" {
  service_account_id = google_service_account.web.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${module.portfolio_deployer.service_account_email}"
}

resource "google_service_account_iam_member" "deployer_impersonate_api" {
  service_account_id = google_service_account.api.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${module.portfolio_deployer.service_account_email}"
}

# ── Cloud DNS ────────────────────────────────────────────────────────────────

module "dns" {
  source = "./modules/dns-zone"

  project_id  = var.project_id
  zone_name   = "cole-eckelberry-com"
  domain      = var.domain
  description = "cole-eckelberry.com — managed by Terraform"

  # Fill these in after running `gcloud run domain-mappings create` for each service.
  # GCP provides the CNAME target in the output.
  cloud_run_cname     = var.web_cname_target
  api_cloud_run_cname = var.api_cname_target
}

# Google domain ownership verification — required before Cloud Run domain mappings.
resource "google_dns_record_set" "google_site_verification" {
  project      = var.project_id
  managed_zone = module.dns.zone_name
  name         = "${var.domain}."
  type         = "TXT"
  ttl          = 300
  rrdatas      = ["\"google-site-verification=7AGf-WoAKUZO5_JzkEA4gGxisjrjvdCG5rlXQYDMIyo\""]
}

# ── DNS records from Cloud Run domain mappings ───────────────────────────────

resource "google_dns_record_set" "root_a" {
  project      = var.project_id
  managed_zone = module.dns.zone_name
  name         = "${var.domain}."
  type         = "A"
  ttl          = 300
  rrdatas = [
    "216.239.32.21",
    "216.239.34.21",
    "216.239.36.21",
    "216.239.38.21",
  ]
}

resource "google_dns_record_set" "root_aaaa" {
  project      = var.project_id
  managed_zone = module.dns.zone_name
  name         = "${var.domain}."
  type         = "AAAA"
  ttl          = 300
  rrdatas = [
    "2001:4860:4802:32::15",
    "2001:4860:4802:34::15",
    "2001:4860:4802:36::15",
    "2001:4860:4802:38::15",
  ]
}

resource "google_dns_record_set" "api_cname" {
  project      = var.project_id
  managed_zone = module.dns.zone_name
  name         = "api.${var.domain}."
  type         = "CNAME"
  ttl          = 300
  rrdatas      = ["ghs.googlehosted.com."]
}

# ── Billing budget ───────────────────────────────────────────────────────────

resource "google_monitoring_notification_channel" "email" {
  project      = var.project_id
  display_name = "Cole Email"
  type         = "email"
  labels = {
    email_address = "cole.eckelberry@gmail.com"
  }
}

resource "google_billing_budget" "monthly" {
  billing_account = "01D7AF-A6A7EA-9B1DF6"
  display_name    = "Portfolio — $50/month"

  budget_filter {
    projects = ["projects/651289856798"]
  }

  amount {
    specified_amount {
      currency_code = "USD"
      units         = "50"
    }
  }

  threshold_rules {
    threshold_percent = 0.5
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 0.9
    spend_basis       = "CURRENT_SPEND"
  }

  threshold_rules {
    threshold_percent = 1.0
    spend_basis       = "CURRENT_SPEND"
  }

  all_updates_rule {
    monitoring_notification_channels = [
      google_monitoring_notification_channel.email.id,
    ]
    disable_default_iam_recipients = false
  }
}

# ── Shared Postgres instance ──────────────────────────────────────────────────

module "portfolio_db" {
  source     = "./modules/cloud-sql"
  project_id = var.project_id
  region     = var.region
  name       = "portfolio-db"

  # db-g1-small since Four Years Out moved onto this instance (its database and
  # user live in terraform/fouryearsout). Changing tier restarts the instance
  # for a few minutes.
  tier                   = "db-g1-small"
  point_in_time_recovery = true
  retained_backups       = 14
  query_insights         = true

  # Was set by hand on the instance; keep it so the apply doesn't drop it.
  database_flags = {
    max_connections = "200"
  }
}

# Diamond Departures: PAUSED (Cole, 2026-12-12; not actively developed).
# Terraform stops managing its database and user, but they are NOT deleted:
# the data stays on portfolio-db. To resume, delete the `removed` blocks,
# uncomment the resources and `dd_db_password`, then import:
#   terraform import google_sql_database.diamond_departures projects/exalted-kit-496514-s1/instances/portfolio-db/databases/diamond_departures
#   terraform import google_sql_user.diamond_departures exalted-kit-496514-s1/portfolio-db/dd
removed {
  from = google_sql_database.diamond_departures
  lifecycle {
    destroy = false
  }
}

removed {
  from = google_sql_user.diamond_departures
  lifecycle {
    destroy = false
  }
}

# resource "google_sql_database" "diamond_departures" {
#   project  = var.project_id
#   instance = module.portfolio_db.instance_name
#   name     = "diamond_departures"
# }
#
# resource "google_sql_user" "diamond_departures" {
#   project  = var.project_id
#   instance = module.portfolio_db.instance_name
#   name     = "dd"
#   password = var.dd_db_password
# }

# Backend Bakeoff database + user (stub — wired up in the bakeoff workspace)
resource "google_sql_database" "bakeoff" {
  project  = var.project_id
  instance = module.portfolio_db.instance_name
  name     = "bakeoff"
}

resource "google_sql_user" "bakeoff" {
  project  = var.project_id
  instance = module.portfolio_db.instance_name
  name     = "bakeoff"
  password = var.bakeoff_db_password

  # The password is managed out of band (repo rule: secrets never in Terraform).
  # Terraform keeps owning the user but never reads or resets its password, so
  # plans don't need it. Change it with: gcloud sql users set-password bakeoff ...
  lifecycle {
    ignore_changes = [password]
  }
}
