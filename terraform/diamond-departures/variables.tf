variable "project_id" {
  type    = string
  default = "exalted-kit-496514-s1"
}

variable "region" {
  type    = string
  default = "us-west1"
}

variable "wif_pool_name" {
  type        = string
  description = "Full WIF pool resource name from bootstrap"
  default     = "projects/651289856798/locations/global/workloadIdentityPools/github-pool"
}

variable "portfolio_db_connection_name" {
  type        = string
  description = "Cloud SQL connection name from root workspace output (project:region:instance)"
}

variable "registry_url" {
  type        = string
  description = "Artifact Registry base URL"
  default     = "us-west1-docker.pkg.dev/exalted-kit-496514-s1/portfolio"
}

variable "dd_web_image_tag" {
  type    = string
  default = "latest"
}

variable "dd_api_image_tag" {
  type    = string
  default = "latest"
}
