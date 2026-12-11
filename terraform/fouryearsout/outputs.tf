output "lb_ip" {
  description = "Global IP that fouryearsout.org and www point at"
  value       = google_compute_global_address.lb.address
}

output "dns_name_servers" {
  description = "In Namecheap: Domain > Nameservers > Custom DNS, paste these"
  value       = module.dns.name_servers
}

output "web_run_url" {
  description = "Cloud Run URL for fyo-web (blocked to direct traffic; LB only)"
  value       = module.web.url
}

output "api_run_url" {
  description = "Cloud Run URL for fyo-api (private; ID token required)"
  value       = module.api.url
}

output "db_connection_name" {
  description = "For cloud-sql-proxy and migrations"
  value       = data.google_sql_database_instance.shared.connection_name
}

output "data_bucket" {
  value = google_storage_bucket.data.name
}

output "image_base" {
  description = "Push images as <image_base>/web:<sha> and <image_base>/api:<sha>"
  value       = "${var.registry_url}/fouryearsout"
}

output "deployer_sa_email" {
  description = "GitHub secret GCP_SA_EMAIL in CEckelberry/fouryearsout"
  value       = module.deployer.service_account_email
}

output "wif_provider_name" {
  description = "GitHub secret GCP_WORKLOAD_IDENTITY_PROVIDER in CEckelberry/fouryearsout"
  value       = "${var.wif_pool_name}/providers/github-provider"
}

output "valkey_url" {
  value = var.enable_valkey ? "redis://${local.valkey_host}:${local.valkey_port}" : null
}
