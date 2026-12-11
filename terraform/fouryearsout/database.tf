# ── Cloud SQL: dedicated Postgres 18 ─────────────────────────────────────────
# Its own instance (not the shared portfolio-db): accounts, salary
# submissions, reviews and payments need their own backups, PITR and
# maintenance window. Public figures stay in API memory, so load here is light.

resource "google_sql_database_instance" "main" {
  project          = var.project_id
  name             = "fouryearsout-db"
  region           = var.region
  database_version = "POSTGRES_18"

  deletion_protection = true

  settings {
    edition           = "ENTERPRISE" # PG16+ defaults to Enterprise Plus, which has no small tiers
    tier              = var.db_tier
    availability_type = var.db_high_availability ? "REGIONAL" : "ZONAL"
    disk_type         = "PD_SSD"
    disk_size         = 10
    disk_autoresize   = true

    deletion_protection_enabled = true
    user_labels                 = local.labels

    backup_configuration {
      enabled                        = true
      start_time                     = "09:00" # 1-2 AM Pacific
      point_in_time_recovery_enabled = true
      transaction_log_retention_days = 7

      backup_retention_settings {
        retained_backups = 14
      }
    }

    maintenance_window {
      day          = 7 # Sunday
      hour         = 10
      update_track = "stable"
    }

    # Public IP but no authorized networks: only IAM-authenticated
    # connectors (Cloud Run's built-in one, cloud-sql-proxy) can connect.
    ip_configuration {
      ipv4_enabled = true
      ssl_mode     = "ENCRYPTED_ONLY"
    }

    insights_config {
      query_insights_enabled  = true
      record_application_tags = true
      record_client_address   = false
    }

    database_flags {
      name  = "log_min_duration_statement"
      value = "500"
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_sql_database" "app" {
  project  = var.project_id
  instance = google_sql_database_instance.main.name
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
  instance = google_sql_database_instance.main.name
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
  secret_data = "postgres://${google_sql_user.api.name}:${random_password.db_api.result}@localhost/${google_sql_database.app.name}?host=/cloudsql/${google_sql_database_instance.main.connection_name}"
}

resource "google_secret_manager_secret_iam_member" "api_database_url" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.database_url.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.api.email}"
}
