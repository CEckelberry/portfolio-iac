resource "google_project_service" "sqladmin" {
  project            = var.project_id
  service            = "sqladmin.googleapis.com"
  disable_on_destroy = false
}

resource "google_sql_database_instance" "this" {
  project          = var.project_id
  name             = var.name
  region           = var.region
  database_version = var.postgres_version

  deletion_protection = true

  depends_on = [google_project_service.sqladmin]

  settings {
    tier = var.tier

    backup_configuration {
      enabled                        = true
      start_time                     = "03:00"
      point_in_time_recovery_enabled = var.point_in_time_recovery
      transaction_log_retention_days = var.point_in_time_recovery ? 7 : null

      dynamic "backup_retention_settings" {
        for_each = var.retained_backups == null ? [] : [1]
        content {
          retained_backups = var.retained_backups
        }
      }
    }

    dynamic "database_flags" {
      for_each = var.database_flags
      content {
        name  = database_flags.key
        value = database_flags.value
      }
    }

    dynamic "insights_config" {
      for_each = var.query_insights ? [1] : []
      content {
        query_insights_enabled  = true
        record_application_tags = true
        record_client_address   = false
      }
    }

    ip_configuration {
      ipv4_enabled = true
    }
  }
}
