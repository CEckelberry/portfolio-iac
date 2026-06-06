output "registry_url" {
  description = "Artifact Registry base URL — prefix image names with this"
  value       = module.registry.registry_url
}

output "web_url" {
  description = "Cloud Run *.run.app URL for the web service"
  value       = module.web.url
}

output "api_url" {
  description = "Cloud Run *.run.app URL for the API service"
  value       = module.api.url
}

output "dns_name_servers" {
  description = "Point cole-eckelberry.com at these NSes in Namecheap"
  value       = module.dns.name_servers
}

output "portfolio_deployer_sa_email" {
  description = "Set as GCP_SA_EMAIL secret in cole-resume-website repo"
  value       = module.portfolio_deployer.service_account_email
}

output "wif_provider_name" {
  description = "Set as GCP_WORKLOAD_IDENTITY_PROVIDER secret in cole-resume-website repo"
  value       = "projects/651289856798/locations/global/workloadIdentityPools/github-pool/providers/github-provider"
}

output "portfolio_db_connection_name" {
  description = "Pass into diamond-departures and bakeoff workspaces as var.portfolio_db_connection_name"
  value       = module.portfolio_db.connection_name
}
