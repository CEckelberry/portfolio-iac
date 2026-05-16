# Creates a service account for a given repo's GitHub Actions and binds it
# to the shared WIF pool created by _bootstrap.

resource "google_service_account" "this" {
  project      = var.project_id
  account_id   = var.service_account_id
  display_name = var.display_name
  description  = "GitHub Actions deployer for ${var.github_repo}"
}

# Grant each role listed in var.roles to the service account.
resource "google_project_iam_member" "roles" {
  for_each = toset(var.roles)

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.this.email}"
}

# Allow GitHub Actions in the specified repo to impersonate this SA.
resource "google_service_account_iam_member" "wif_binding" {
  service_account_id = google_service_account.this.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${var.wif_pool_name}/attribute.repository/${var.github_repo}"
}
