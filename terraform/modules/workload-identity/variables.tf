variable "project_id" {
  type = string
}

variable "service_account_id" {
  type        = string
  description = "Short SA name, e.g. 'portfolio-deployer'"
}

variable "display_name" {
  type    = string
  default = ""
}

variable "github_repo" {
  type        = string
  description = "GitHub repo in owner/repo format, e.g. 'CEckelberry/cole-resume-website'"
}

variable "wif_pool_name" {
  type        = string
  description = "Full WIF pool resource name from bootstrap output"
}

variable "roles" {
  type        = list(string)
  description = "IAM roles to grant to the service account on the project"
  default     = []
}
