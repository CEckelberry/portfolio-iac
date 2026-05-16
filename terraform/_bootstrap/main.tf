# Bootstrap — run once manually before anything else.
# Creates the GCS state bucket and enables all required APIs.
# State for this module is intentionally local (.terraform/); do not delete it.
#
# Usage:
#   cd terraform/_bootstrap
#   terraform init
#   terraform apply -var="project_id=exalted-kit-496514-s1"

terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
  # Local backend — intentional. This module creates the GCS bucket that
  # everything else uses; it cannot bootstrap itself from that bucket.
}

provider "google" {
  project = var.project_id
  region  = var.region
}

# ── APIs ────────────────────────────────────────────────────────────────────

locals {
  apis = [
    "cloudresourcemanager.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "storage.googleapis.com",
    "run.googleapis.com",
    "artifactregistry.googleapis.com",
    "sqladmin.googleapis.com",
    "secretmanager.googleapis.com",
    "dns.googleapis.com",
    "compute.googleapis.com",
    "container.googleapis.com",
    "monitoring.googleapis.com",
    "logging.googleapis.com",
    "billingbudgets.googleapis.com",
  ]
}

resource "google_project_service" "apis" {
  for_each = toset(local.apis)

  project                    = var.project_id
  service                    = each.value
  disable_dependent_services = false
  disable_on_destroy         = false
}

# ── Terraform state bucket ───────────────────────────────────────────────────

resource "google_storage_bucket" "tfstate" {
  name          = var.state_bucket
  location      = "US"
  project       = var.project_id
  force_destroy = false

  versioning {
    enabled = true
  }

  lifecycle_rule {
    action {
      type = "Delete"
    }
    condition {
      num_newer_versions = 10
    }
  }

  uniform_bucket_level_access = true

  depends_on = [google_project_service.apis]
}

# ── Workload Identity Federation pool (shared across all repos) ──────────────

resource "google_iam_workload_identity_pool" "github" {
  project                   = var.project_id
  workload_identity_pool_id = "github-pool"
  display_name              = "GitHub Actions"
  description               = "WIF pool for all CEckelberry GitHub repos"

  depends_on = [google_project_service.apis]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-provider"
  display_name                       = "GitHub OIDC"

  attribute_mapping = {
    "google.subject"            = "assertion.sub"
    "attribute.repository"      = "assertion.repository"
    "attribute.repository_owner" = "assertion.repository_owner"
    "attribute.actor"           = "assertion.actor"
    "attribute.ref"             = "assertion.ref"
  }

  # Only tokens from CEckelberry org repos are accepted.
  attribute_condition = "attribute.repository_owner == \"CEckelberry\""

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

# ── Terraform CI service account (used by portfolio-iac GitHub Actions) ──────

resource "google_service_account" "terraform_ci" {
  project      = var.project_id
  account_id   = "terraform-ci"
  display_name = "Terraform CI (GitHub Actions)"
  description  = "Used by portfolio-iac GitHub Actions to run terraform plan/apply"
}

# Grant the SA enough permissions to manage all infra in the project.
resource "google_project_iam_member" "terraform_ci_editor" {
  project = var.project_id
  role    = "roles/editor"
  member  = "serviceAccount:${google_service_account.terraform_ci.email}"
}

# Also needs to manage IAM bindings (editor doesn't cover this).
resource "google_project_iam_member" "terraform_ci_security_admin" {
  project = var.project_id
  role    = "roles/iam.securityAdmin"
  member  = "serviceAccount:${google_service_account.terraform_ci.email}"
}

# Allow the portfolio-iac repo's GitHub Actions to impersonate this SA.
resource "google_service_account_iam_member" "terraform_ci_wif" {
  service_account_id = google_service_account.terraform_ci.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/CEckelberry/portfolio-iac"
}
