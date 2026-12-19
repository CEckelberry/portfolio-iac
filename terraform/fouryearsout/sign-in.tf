# ── Social sign-in (api/src/accounts/oauth.rs) and admin ─────────────────────
# Secrets are created by hand with gcloud (not by Terraform), e.g.
#   printf '%s' "$ID" | gcloud secrets create fyo-google-client-id --data-file=- --replication-policy=automatic
#   gcloud secrets add-iam-policy-binding fyo-google-client-id \
#     --member=serviceAccount:fyo-api@exalted-kit-496514-s1.iam.gserviceaccount.com --role=roles/secretmanager.secretAccessor
# Terraform only reads them (data sources), so a plan fails clearly if one is
# missing, and mounts them on fyo-api. A provider turns on in the app only when
# all of its vars are set.

locals {
  sign_in_secrets = {
    google = {
      FYO_GOOGLE_CLIENT_ID     = "fyo-google-client-id"
      FYO_GOOGLE_CLIENT_SECRET = "fyo-google-client-secret"
    }
    linkedin = {
      FYO_LINKEDIN_CLIENT_ID     = "fyo-linkedin-client-id"
      FYO_LINKEDIN_CLIENT_SECRET = "fyo-linkedin-client-secret"
    }
    apple = {
      FYO_APPLE_SERVICES_ID = "fyo-apple-services-id"
      FYO_APPLE_TEAM_ID     = "fyo-apple-team-id"
      FYO_APPLE_KEY_ID      = "fyo-apple-key-id"
      FYO_APPLE_PRIVATE_KEY = "fyo-apple-private-key" # full .p8 text
    }
  }

  # env var name => secret id, for the enabled providers only
  sign_in_env = merge([for p in var.sign_in_providers : local.sign_in_secrets[p]]...)
}

data "google_secret_manager_secret" "sign_in" {
  for_each  = local.sign_in_env
  project   = var.project_id
  secret_id = each.value
}
