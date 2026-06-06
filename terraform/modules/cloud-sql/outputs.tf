output "instance_name" {
  description = "Cloud SQL instance name"
  value       = google_sql_database_instance.this.name
}

output "connection_name" {
  description = "project:region:instance — use in Cloud Run cloudsql-instances annotation"
  value       = google_sql_database_instance.this.connection_name
}
