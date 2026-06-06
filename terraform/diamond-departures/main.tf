# Diamond Departures — app-specific GCP resources.
# See docs/specs/2026-06-06-diamond-departures-infra-design.md

# ── Service accounts ─────────────────────────────────────────────────────────

resource "google_service_account" "web" {
  project      = var.project_id
  account_id   = "dd-web"
  display_name = "Diamond Departures web (Cloud Run)"
}

resource "google_service_account" "api" {
  project      = var.project_id
  account_id   = "dd-api"
  display_name = "Diamond Departures API (Cloud Run)"
}

# dd-api needs to connect to Cloud SQL via Auth Proxy.
resource "google_project_iam_member" "api_cloudsql" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.api.email}"
}

# dd-api needs to read Secret Manager secrets at runtime.
resource "google_project_iam_member" "api_secret_accessor" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.api.email}"
}

# ── Secret Manager ───────────────────────────────────────────────────────────

resource "google_project_service" "secretmanager" {
  project            = var.project_id
  service            = "secretmanager.googleapis.com"
  disable_on_destroy = false
}

locals {
  # Secrets consumed by dd-api (FastAPI).
  api_secret_names = toset([
    "dd-supabase-jwt-secret",
    "dd-creem-api-key",
    "dd-creem-webhook-secret",
    "dd-creem-product-id",
    "dd-resend-api-key",
    "dd-public-url",
    "dd-database-url",
  ])

  # Secrets consumed by dd-web (SvelteKit).
  web_secret_names = toset([
    "dd-public-supabase-url",
    "dd-public-supabase-anon-key",
  ])
}

resource "google_secret_manager_secret" "api" {
  for_each  = local.api_secret_names
  project   = var.project_id
  secret_id = each.value

  replication {
    auto {}
  }

  depends_on = [google_project_service.secretmanager]
}

resource "google_secret_manager_secret" "web" {
  for_each  = local.web_secret_names
  project   = var.project_id
  secret_id = each.value

  replication {
    auto {}
  }

  depends_on = [google_project_service.secretmanager]
}

# dd-web gets per-secret access to only the two secrets it needs.
resource "google_secret_manager_secret_iam_member" "web_accessor" {
  for_each  = local.web_secret_names
  project   = var.project_id
  secret_id = google_secret_manager_secret.web[each.key].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.web.email}"
}
