# PAUSED (2026-12-12): commented out while Diamond Departures isn't being worked on.
# See paused.tf. Uncomment this file and delete paused.tf to resume; state is untouched.

# output "dd_web_url" {
#   description = "Cloud Run *.run.app URL for the web service"
#   value       = module.web.url
# }
#
# output "dd_api_url" {
#   description = "Cloud Run *.run.app URL for the API service"
#   value       = module.api.url
# }
#
# output "dd_dns_name_servers" {
#   description = "Point diamond-departures.com at these NS records in Namecheap"
#   value       = module.dd_dns.name_servers
# }
#
# output "dd_deployer_sa_email" {
#   description = "Set as GCP_SA_EMAIL secret in the diamond-departures GitHub repo"
#   value       = module.dd_deployer.service_account_email
# }
#
# output "wif_provider_name" {
#   description = "Set as GCP_WORKLOAD_IDENTITY_PROVIDER secret in the diamond-departures GitHub repo"
#   value       = "projects/651289856798/locations/global/workloadIdentityPools/github-pool/providers/github-provider"
# }
