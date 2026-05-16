variable "project_id" {
  type = string
}

variable "zone_name" {
  type        = string
  description = "Cloud DNS managed zone resource name (no dots, e.g. 'cole-eckelberry-com')"
}

variable "domain" {
  type        = string
  description = "Domain name without trailing dot, e.g. 'cole-eckelberry.com'"
}

variable "description" {
  type    = string
  default = ""
}

# After running `gcloud run domain-mappings create`, GCP gives you a CNAME target.
# Set these here to wire DNS. Leave empty to manage records out-of-band.
variable "cloud_run_cname" {
  type        = string
  default     = ""
  description = "CNAME target for the root domain (from Cloud Run domain mapping)"
}

variable "api_cloud_run_cname" {
  type        = string
  default     = ""
  description = "CNAME target for api.<domain> (from Cloud Run domain mapping)"
}
