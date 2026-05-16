output "state_bucket" {
  description = "GCS bucket name — paste into terraform/main.tf backend block"
  value       = google_storage_bucket.tfstate.name
}

output "wif_pool_name" {
  description = "Full WIF pool resource name"
  value       = google_iam_workload_identity_pool.github.name
}

output "wif_provider_name" {
  description = "Full WIF provider resource name — use in GitHub Actions google-github-actions/auth"
  value       = google_iam_workload_identity_pool_provider.github.name
}

output "terraform_ci_sa_email" {
  description = "Terraform CI service account email — set as GCP_SA_EMAIL secret in portfolio-iac repo"
  value       = google_service_account.terraform_ci.email
}
