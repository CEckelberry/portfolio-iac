variable "project_id" {
  type = string
}

variable "location" {
  type    = string
  default = "us-west1"
}

variable "repository_id" {
  type        = string
  description = "Short name for the registry (e.g. 'portfolio')"
}

variable "description" {
  type    = string
  default = ""
}
