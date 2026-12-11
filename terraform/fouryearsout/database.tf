# ── Cloud SQL: own database + user on the shared portfolio-db instance ───────
# The instance itself (tier, backups, PITR) is managed in ../main.tf.
# Public figures stay in API memory, so this database only holds accounts,
# salary submissions, reviews, payments and the inbox.

data "google_sql_database_instance" "shared" {
  project = var.project_id
  name    = var.db_instance
}

resource "google_sql_database" "app" {
  project  = var.project_id
  instance = data.google_sql_database_instance.shared.name
  name     = "fouryearsout"
}

# The password lives in Terraform state (as with the shared instance's users)
# and in one Secret Manager secret that only fyo-api can read.
resource "random_password" "db_api" {
  length  = 32
  special = false # URL-safe inside DATABASE_URL
}

resource "google_sql_user" "api" {
  project  = var.project_id
  instance = data.google_sql_database_instance.shared.name
  name     = "fyo_api"
  password = random_password.db_api.result
}

resource "google_secret_manager_secret" "database_url" {
  project   = var.project_id
  secret_id = "fyo-database-url"

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

# sqlx form for the Cloud Run unix socket at /cloudsql/<connection name>.
resource "google_secret_manager_secret_version" "database_url" {
  secret      = google_secret_manager_secret.database_url.id
  secret_data = "postgres://${google_sql_user.api.name}:${random_password.db_api.result}@localhost/${google_sql_database.app.name}?host=/cloudsql/${data.google_sql_database_instance.shared.connection_name}"
}

resource "google_secret_manager_secret_iam_member" "api_database_url" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.database_url.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.api.email}"
}
