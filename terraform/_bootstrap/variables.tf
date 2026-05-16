variable "project_id" {
  description = "GCP project ID"
  type        = string
  default     = "exalted-kit-496514-s1"
}

variable "region" {
  description = "Default GCP region"
  type        = string
  default     = "us-west1"
}

variable "state_bucket" {
  description = "Name of the GCS bucket that holds Terraform state"
  type        = string
  default     = "coleeckelberry-tfstate"
}
