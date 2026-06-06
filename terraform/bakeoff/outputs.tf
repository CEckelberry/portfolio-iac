output "bakeoff_cluster_name" {
  description = "GKE cluster name"
  value       = module.cluster.cluster_name
}

output "bakeoff_dns_name_servers" {
  description = "Point backend-bakeoff.com at these NS records in Namecheap"
  value       = module.bakeoff_dns.name_servers
}

output "bakeoff_deployer_sa_email" {
  description = "Set as GCP_SA_EMAIL in the backend-bakeoff GitHub repo"
  value       = module.bakeoff_deployer.service_account_email
}

output "wif_provider_name" {
  description = "Set as GCP_WORKLOAD_IDENTITY_PROVIDER in the backend-bakeoff GitHub repo"
  value       = "projects/651289856798/locations/global/workloadIdentityPools/github-pool/providers/github-provider"
}

output "bakeoff_workload_sa_email" {
  description = "Use as serviceAccountName annotation in K8s pod specs"
  value       = google_service_account.workload.email
}
