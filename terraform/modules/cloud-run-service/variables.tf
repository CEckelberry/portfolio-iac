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
