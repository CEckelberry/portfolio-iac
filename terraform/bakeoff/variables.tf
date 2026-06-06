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

variable "argocd_lb_ip" {
  type        = string
  description = "Argo CD LoadBalancer IP — set after first apply once assigned"
  default     = ""
}
