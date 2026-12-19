variable "project_id" {
  description = "GCP project ID"
  type        = string
  default     = "exalted-kit-496514-s1"
}

variable "region" {
  description = "GCP region for all resources"
  type        = string
  default     = "us-west1"
}

variable "domain" {
  description = "Primary domain (no trailing dot)"
  type        = string
  default     = "cole-eckelberry.com"
}

# WIF pool name output from _bootstrap — hardcode here after running bootstrap.
variable "wif_pool_name" {
  description = "Full WIF pool resource name from _bootstrap output"
  type        = string
  default     = "projects/651289856798/locations/global/workloadIdentityPools/github-pool"
}

# Image tags — overridden by GitHub Actions on deploy; use 'latest' for initial apply.
variable "web_image_tag" {
  description = "Docker image tag for the web service"
  type        = string
  default     = "latest"
}

variable "api_image_tag" {
  description = "Docker image tag for the API service"
  type        = string
  default     = "latest"
}

# Set after creating Cloud Run domain mappings. Empty = no DNS records written.
variable "web_cname_target" {
  description = "CNAME target for cole-eckelberry.com (from Cloud Run domain mapping)"
  type        = string
  default     = ""
}

variable "api_cname_target" {
  description = "CNAME target for api.cole-eckelberry.com (from Cloud Run domain mapping)"
  type        = string
  default     = ""
}

# Diamond Departures paused (see main.tf):
# variable "dd_db_password" {
#   type        = string
#   sensitive   = true
#   description = "Password for the 'dd' Postgres user in the diamond_departures database"
# }

variable "bakeoff_db_password" {
  type        = string
  sensitive   = true
  default     = null
  description = "Only needed if the 'bakeoff' Postgres user is ever re-created. Ignored after that (see main.tf)."
}
