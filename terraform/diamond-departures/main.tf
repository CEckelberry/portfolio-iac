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
