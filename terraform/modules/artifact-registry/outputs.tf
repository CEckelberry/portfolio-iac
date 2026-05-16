output "repository_id" {
  value = google_artifact_registry_repository.this.repository_id
}

output "location" {
  value = google_artifact_registry_repository.this.location
}

# e.g. us-central1-docker.pkg.dev/exalted-kit-496514-s1/portfolio
output "registry_url" {
  value = "${google_artifact_registry_repository.this.location}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.this.repository_id}"
}
