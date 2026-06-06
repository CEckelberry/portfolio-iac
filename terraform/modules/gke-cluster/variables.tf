variable "project_id" {
  type = string
}

variable "zone" {
  type        = string
  description = "GCP zone (e.g. us-west1-a)"
}

variable "cluster_name" {
  type        = string
  description = "GKE cluster resource name"
}

variable "machine_type" {
  type        = string
  description = "Node machine type"
  default     = "e2-small"
}

variable "node_count" {
  type        = number
  description = "Nodes in the main node pool"
  default     = 2
}
