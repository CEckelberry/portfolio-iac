variable "project_id" {
  type = string
}

variable "location" {
  type    = string
  default = "us-west1"
}

variable "name" {
  type        = string
  description = "Cloud Run service name"
}

variable "image" {
  type        = string
  description = "Full container image reference (e.g. us-central1-docker.pkg.dev/...)"
}

variable "port" {
  type        = number
  description = "Port the container listens on"
  default     = 8080
}

variable "cpu" {
  type    = string
  default = "1000m"
}

variable "memory" {
  type    = string
  default = "256Mi"
}

variable "min_instances" {
  type    = number
  default = 0
}

variable "max_instances" {
  type    = number
  default = 3
}

variable "env_vars" {
  type        = map(string)
  default     = {}
  description = "Plain-text environment variables"
}

variable "secret_env_vars" {
  type = map(object({
    secret  = string
    version = string
  }))
  default     = {}
  description = "Environment variables sourced from Secret Manager"
}

variable "health_check_path" {
  type    = string
  default = "/"
}

variable "service_account_email" {
  type        = string
  description = "Service account the container runs as"
}

variable "allow_unauthenticated" {
  type        = bool
  default     = true
  description = "Allow public (unauthenticated) invocations"
}

variable "cloud_sql_connection_name" {
  type        = string
  description = "Cloud SQL connection name for Auth Proxy (project:region:instance). Empty = no Cloud SQL."
  default     = ""
}

# ── Optional settings (defaults keep existing services unchanged) ────────────

variable "ingress" {
  type        = string
  default     = null
  description = "INGRESS_TRAFFIC_ALL | INGRESS_TRAFFIC_INTERNAL_ONLY | INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER. Null = provider default (ALL)."
}

variable "labels" {
  type        = map(string)
  default     = null
  description = "Labels on the service and its revisions (used for billing breakdowns)"
}

variable "startup_cpu_boost" {
  type        = bool
  default     = null
  description = "Give the container extra CPU while it starts (shorter cold starts)"
}

variable "invoker_members" {
  type        = list(string)
  default     = []
  description = "Extra principals granted roles/run.invoker, e.g. serviceAccount:web@..."
}

variable "vpc_network" {
  type        = string
  default     = ""
  description = "VPC network for Direct VPC egress (needs vpc_subnetwork)"
}

variable "vpc_subnetwork" {
  type        = string
  default     = ""
  description = "Subnetwork for Direct VPC egress. Empty = no VPC egress."
}

variable "vpc_egress" {
  type        = string
  default     = "PRIVATE_RANGES_ONLY"
  description = "PRIVATE_RANGES_ONLY or ALL_TRAFFIC"
}
