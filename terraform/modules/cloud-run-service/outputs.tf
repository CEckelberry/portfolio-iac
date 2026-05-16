output "service_name" {
  value = google_cloud_run_v2_service.this.name
}

output "url" {
  description = "The *.run.app URL assigned by Cloud Run"
  value       = google_cloud_run_v2_service.this.uri
}

output "service_id" {
  value = google_cloud_run_v2_service.this.id
}
