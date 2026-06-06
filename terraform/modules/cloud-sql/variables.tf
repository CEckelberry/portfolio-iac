variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "name" {
  type        = string
  description = "Cloud SQL instance name, e.g. 'portfolio-db'"
}

variable "tier" {
  type        = string
  description = "Machine type, e.g. db-f1-micro"
  default     = "db-f1-micro"
}

variable "postgres_version" {
  type    = string
  default = "POSTGRES_15"
}
