# Four Years Out (fouryearsout.org): app-specific GCP resources.
# Design and runbook: ./README.md
#
#   visitor ─► Cloud CDN + Cloud Armor ─► global HTTPS LB ─► fyo-web (SvelteKit, Cloud Run)
#                                                              │ ID token
#                                                              ▼
#                                                           fyo-api (Rust, Cloud Run, private)
#                                                              │ unix socket
#                                                              ▼
#                                                           portfolio-db (shared Cloud SQL), database fouryearsout

locals {
  labels = {
    app        = "fouryearsout"
    managed-by = "terraform"
  }

  origin = "https://${var.domain}"

  apis = toset(concat([
    "run.googleapis.com",
    "compute.googleapis.com",
    "sqladmin.googleapis.com",
    "secretmanager.googleapis.com",
    "dns.googleapis.com",
    "monitoring.googleapis.com",
    "logging.googleapis.com",
    "billingbudgets.googleapis.com",
    ], var.enable_valkey ? [
    "memorystore.googleapis.com",
    "networkconnectivity.googleapis.com",
    "serviceconsumermanagement.googleapis.com",
  ] : []))

  # Secret Manager secrets the API may read, mapped to the env var it gets.
  # Terraform creates the empty secret; values are added out of band:
  #   printf '%s' "$VALUE" | gcloud secrets versions add fyo-polar-access-token --data-file=-
  app_secrets = {
    "fyo-polar-access-token"    = "POLAR_ACCESS_TOKEN"    # api/src/accounts/payments.rs
    "fyo-polar-webhook-secret"  = "POLAR_WEBHOOK_SECRET"  # Polar ▸ Settings ▸ Webhooks
    "fyo-resend-api-key"        = "RESEND_API_KEY"        # magic-link email (mailer.rs)
    "fyo-postmark-server-token" = "POSTMARK_SERVER_TOKEN" # alternative mail provider
  }

  # Plain (non-secret) API settings. Empty values are dropped, so the app's defaults apply.
  api_config = { for k, v in {
    FYO_ENV                 = "production" # secure cookies, no dev sign-in links or dev checkout
    FYO_SITE_URL            = local.origin # links in sign-in emails
    MAIL_FROM               = var.mail_from
    FYO_MAIL_PROVIDER       = var.mail_provider
    FYO_PAYWALL             = var.paywall
    FYO_FOUNDING_CAP        = var.founding_cap == null ? "" : tostring(var.founding_cap)
    FYO_REVIEWS_PREMODERATE = var.reviews_premoderate ? "1" : ""
    POLAR_SERVER            = var.polar_server
    POLAR_PRODUCT_FOUNDING  = lookup(var.polar_products, "founding", "")
    POLAR_PRODUCT_YEARLY    = lookup(var.polar_products, "yearly", "")
    POLAR_PRODUCT_LIFETIME  = lookup(var.polar_products, "lifetime", "")
    FYO_ADMIN_EMAILS        = join(",", var.admin_emails) # /admin allow list; empty = no admins
  } : k => v if v != "" }
}

resource "google_project_service" "apis" {
  for_each           = local.apis
  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}

# ── Service accounts ─────────────────────────────────────────────────────────

resource "google_service_account" "web" {
  project      = var.project_id
  account_id   = "fyo-web"
  display_name = "Four Years Out web (Cloud Run)"
}

resource "google_service_account" "api" {
  project      = var.project_id
  account_id   = "fyo-api"
  display_name = "Four Years Out API (Cloud Run)"
}

resource "google_project_iam_member" "api_cloudsql" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.api.email}"
}

# ── Data bucket (Scorecard snapshots, exports, later uploads) ────────────────

resource "google_storage_bucket" "data" {
  project                     = var.project_id
  name                        = "${var.project_id}-fouryearsout-data"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  versioning {
    enabled = true
  }

  lifecycle_rule {
    action {
      type = "Delete"
    }
    condition {
      num_newer_versions = 5
    }
  }
}

resource "google_storage_bucket_iam_member" "api_data_reader" {
  bucket = google_storage_bucket.data.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.api.email}"
}

# ── Secrets ──────────────────────────────────────────────────────────────────

resource "google_secret_manager_secret" "app" {
  for_each  = local.app_secrets
  project   = var.project_id
  secret_id = each.key

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_iam_member" "api_app" {
  for_each  = local.app_secrets
  project   = var.project_id
  secret_id = google_secret_manager_secret.app[each.key].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.api.email}"
}

# Salt for the hashed IP / session keys on salary submissions and reviews.
# Generated once; rotating it resets per-network rate limits and duplicate checks.
resource "random_password" "hash_salt" {
  length  = 48
  special = false
}

resource "google_secret_manager_secret" "hash_salt" {
  project   = var.project_id
  secret_id = "fyo-hash-salt"

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_version" "hash_salt" {
  secret      = google_secret_manager_secret.hash_salt.id
  secret_data = random_password.hash_salt.result
}

resource "google_secret_manager_secret_iam_member" "api_hash_salt" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.hash_salt.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.api.email}"
}

# ── Cloud Run: API (Rust / Axum), private ────────────────────────────────────
# No public invoker. Only fyo-web may call it, with a Google ID token
# (audience = the API's run.app URL). Public data never leaves except
# through pages, which keeps the future paywall meaningful.

module "api" {
  source = "../modules/cloud-run-service"

  project_id                = var.project_id
  location                  = var.region
  name                      = "fyo-api"
  image                     = var.api_image
  port                      = 8080
  memory                    = var.api_memory
  cpu                       = "1000m"
  min_instances             = var.api_min_instances
  max_instances             = var.api_max_instances
  health_check_path         = "/healthz"
  service_account_email     = google_service_account.api.email
  allow_unauthenticated     = false
  invoker_members           = ["serviceAccount:${google_service_account.web.email}"]
  startup_cpu_boost         = true
  cloud_sql_connection_name = data.google_sql_database_instance.shared.connection_name

  vpc_network    = var.enable_valkey ? google_compute_network.main[0].id : ""
  vpc_subnetwork = var.enable_valkey ? google_compute_subnetwork.run[0].id : ""

  env_vars = merge(local.api_config, {
    RUST_LOG             = "info"
    FYO_DATA_BUCKET      = google_storage_bucket.data.name
    GOOGLE_CLOUD_PROJECT = var.project_id
    }, var.enable_valkey ? {
    VALKEY_URL = "redis://${local.valkey_host}:${local.valkey_port}"
  } : {})

  secret_env_vars = merge(
    {
      DATABASE_URL  = { secret = google_secret_manager_secret.database_url.secret_id, version = "latest" }
      FYO_HASH_SALT = { secret = google_secret_manager_secret.hash_salt.secret_id, version = "latest" }
    },
    { for name in var.mounted_secrets : local.app_secrets[name] => { secret = google_secret_manager_secret.app[name].secret_id, version = "latest" } },
    { for env, _ in local.sign_in_env : env => { secret = data.google_secret_manager_secret.sign_in[env].secret_id, version = "latest" } },
  )

  depends_on = [
    google_project_service.apis,
    google_secret_manager_secret_version.database_url,
    google_secret_manager_secret_iam_member.api_database_url,
    google_secret_manager_secret_version.hash_salt,
    google_secret_manager_secret_iam_member.api_hash_salt,
  ]
}

# ── Cloud Run: web (SvelteKit, adapter-node) ─────────────────────────────────
# Only reachable through the load balancer, so every visitor goes through
# Cloud CDN and Cloud Armor.

module "web" {
  source = "../modules/cloud-run-service"

  project_id            = var.project_id
  location              = var.region
  name                  = "fyo-web"
  image                 = var.web_image
  port                  = 3000
  memory                = "512Mi"
  cpu                   = "1000m"
  min_instances         = var.web_min_instances
  max_instances         = var.web_max_instances
  health_check_path     = "/robots.txt"
  service_account_email = google_service_account.web.email
  allow_unauthenticated = true # the LB calls it as allUsers; ingress below blocks direct run.app hits
  ingress               = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
  startup_cpu_boost     = true

  env_vars = {
    NODE_ENV     = "production"
    ORIGIN       = local.origin # adapter-node needs this for form actions / CSRF
    API_URL      = module.api.url
    API_AUDIENCE = module.api.url # web mints an ID token for this audience
  }

  depends_on = [google_project_service.apis]
}

# ── GitHub Actions deployer for CEckelberry/fouryearsout ─────────────────────

module "deployer" {
  source = "../modules/workload-identity"

  project_id         = var.project_id
  service_account_id = "fyo-deployer"
  display_name       = "fouryearsout-deployer (GitHub Actions)"
  github_repo        = "CEckelberry/fouryearsout"
  wif_pool_name      = var.wif_pool_name

  roles = [
    "roles/run.developer",
    "roles/artifactregistry.writer",
  ]
}

# Act as the runtime SAs only (no project-wide serviceAccountUser).
resource "google_service_account_iam_member" "deployer_as_web" {
  service_account_id = google_service_account.web.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${module.deployer.service_account_email}"
}

resource "google_service_account_iam_member" "deployer_as_api" {
  service_account_id = google_service_account.api.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${module.deployer.service_account_email}"
}

# CI uploads fresh Scorecard snapshots here.
resource "google_storage_bucket_iam_member" "deployer_data_writer" {
  bucket = google_storage_bucket.data.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${module.deployer.service_account_email}"
}
