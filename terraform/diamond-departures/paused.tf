# Diamond Departures is PAUSED (Cole, 2026-12-12). main.tf and outputs.tf are commented out.
#
# Its GCP resources are still there, untouched: Cloud Run services (scale to zero, ~$0 idle),
# secrets, the DNS zone and records. Its database lives on portfolio-db and is no longer
# managed by the root workspace either (see ../main.tf `removed` blocks).
#
# With the config commented out, a plan or apply in this folder would try to DESTROY all of
# it. This guard makes every plan fail instead. To resume: uncomment main.tf and outputs.tf,
# then delete this file. To actually tear it down, do that deliberately and run
#   terraform plan -destroy -var paused_guard_override=true

variable "paused_guard_override" {
  type    = bool
  default = false

  validation {
    condition     = var.paused_guard_override
    error_message = "Diamond Departures is paused: its config is commented out, so a plan here would destroy its live resources. See paused.tf."
  }
}
