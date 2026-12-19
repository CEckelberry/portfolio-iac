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

variable "point_in_time_recovery" {
  type        = bool
  description = "Keep write-ahead logs (7 days) so the DB can be restored to any second"
  default     = false
}

variable "retained_backups" {
  type        = number
  description = "Daily backups to keep. Null = Cloud SQL default (7)."
  default     = null
}

variable "query_insights" {
  type        = bool
  description = "Query Insights (slow query tracking). Free."
  default     = false
}

variable "database_flags" {
  type        = map(string)
  description = "Postgres flags, e.g. { max_connections = \"200\" }"
  default     = {}
}
