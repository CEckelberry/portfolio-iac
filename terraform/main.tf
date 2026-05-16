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
  project = var.project_id
  region  = var.region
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

  project_id  = var.project_id
  location    = var.region
  name        = "portfolio-web"
  image       = "${module.registry.registry_url}/web:${var.web_image_tag}"
  port        = 3000
  memory      = "256Mi"
  cpu         = "1000m"
  min_instances = 0
  max_instances = 3

  health_check_path     = "/healthz"
  service_account_email = google_service_account.web.email
  allow_unauthenticated = true

  env_vars = {
    PUBLIC_API_BASE_URL = "https://api.${var.domain}"
    NODE_ENV            = "production"
  }
}

# ── Cloud Run: Go API ────────────────────────────────────────────────────────

module "api" {
  source = "./modules/cloud-run-service"

  project_id  = var.project_id
  location    = var.region
  name        = "portfolio-api"
  image       = "${module.registry.registry_url}/api:${var.api_image_tag}"
  port        = 8080
  memory      = "256Mi"
  cpu         = "1000m"
  min_instances = 0
  max_instances = 3

  health_check_path     = "/healthz"
  service_account_email = google_service_account.api.email
  allow_unauthenticated = true

  env_vars = {
    ENVIRONMENT = "production"
    DOMAIN      = var.domain
  }

  secret_env_vars = {
    DATABASE_URL = {
      secret  = "portfolio-database-url"
      version = "latest"
    }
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
