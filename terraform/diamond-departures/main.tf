# PAUSED (2026-12-12): commented out while Diamond Departures isn't being worked on.
# See paused.tf. Uncomment this file and delete paused.tf to resume; state is untouched.

# # Diamond Departures — app-specific GCP resources.
# # See docs/specs/2026-06-06-diamond-departures-infra-design.md
#
# # ── Service accounts ─────────────────────────────────────────────────────────
#
# resource "google_service_account" "web" {
#   project      = var.project_id
#   account_id   = "dd-web"
#   display_name = "Diamond Departures web (Cloud Run)"
# }
#
# resource "google_service_account" "api" {
#   project      = var.project_id
#   account_id   = "dd-api"
#   display_name = "Diamond Departures API (Cloud Run)"
# }
#
# # dd-api needs to connect to Cloud SQL via Auth Proxy.
# resource "google_project_iam_member" "api_cloudsql" {
#   project = var.project_id
#   role    = "roles/cloudsql.client"
#   member  = "serviceAccount:${google_service_account.api.email}"
# }
#
# # dd-api needs to read Secret Manager secrets at runtime.
# resource "google_project_iam_member" "api_secret_accessor" {
#   project = var.project_id
#   role    = "roles/secretmanager.secretAccessor"
#   member  = "serviceAccount:${google_service_account.api.email}"
# }
#
# # ── Secret Manager ───────────────────────────────────────────────────────────
#
# resource "google_project_service" "secretmanager" {
#   project            = var.project_id
#   service            = "secretmanager.googleapis.com"
#   disable_on_destroy = false
# }
#
# locals {
#   # Secrets consumed by dd-api (FastAPI).
#   api_secret_names = toset([
#     "dd-supabase-jwt-secret",
#     "dd-creem-api-key",
#     "dd-creem-webhook-secret",
#     "dd-creem-product-id",
#     "dd-resend-api-key",
#     "dd-public-url",
#     "dd-database-url",
#   ])
#
#   # Secrets consumed by dd-web (SvelteKit).
#   web_secret_names = toset([
#     "dd-public-supabase-url",
#     "dd-public-supabase-anon-key",
#   ])
# }
#
# resource "google_secret_manager_secret" "api" {
#   for_each  = local.api_secret_names
#   project   = var.project_id
#   secret_id = each.value
#
#   replication {
#     auto {}
#   }
#
#   depends_on = [google_project_service.secretmanager]
# }
#
# resource "google_secret_manager_secret" "web" {
#   for_each  = local.web_secret_names
#   project   = var.project_id
#   secret_id = each.value
#
#   replication {
#     auto {}
#   }
#
#   depends_on = [google_project_service.secretmanager]
# }
#
# # dd-web gets per-secret access to only the two secrets it needs.
# resource "google_secret_manager_secret_iam_member" "web_accessor" {
#   for_each  = local.web_secret_names
#   project   = var.project_id
#   secret_id = google_secret_manager_secret.web[each.key].secret_id
#   role      = "roles/secretmanager.secretAccessor"
#   member    = "serviceAccount:${google_service_account.web.email}"
# }
#
# # ── Cloud Run: API (FastAPI) ──────────────────────────────────────────────────
#
# module "api" {
#   source = "../modules/cloud-run-service"
#
#   project_id                = var.project_id
#   location                  = var.region
#   name                      = "dd-api"
#   image                     = "${var.registry_url}/diamond-departures/api:${var.dd_api_image_tag}"
#   port                      = 8080
#   memory                    = "512Mi"
#   cpu                       = "1000m"
#   min_instances             = 0
#   max_instances             = 3
#   health_check_path         = "/api/health"
#   service_account_email     = google_service_account.api.email
#   allow_unauthenticated     = true
#   cloud_sql_connection_name = var.portfolio_db_connection_name
#
#   secret_env_vars = {
#     SUPABASE_JWT_SECRET  = { secret = google_secret_manager_secret.api["dd-supabase-jwt-secret"].secret_id, version = "latest" }
#     CREEM_API_KEY        = { secret = google_secret_manager_secret.api["dd-creem-api-key"].secret_id, version = "latest" }
#     CREEM_WEBHOOK_SECRET = { secret = google_secret_manager_secret.api["dd-creem-webhook-secret"].secret_id, version = "latest" }
#     CREEM_PRODUCT_ID     = { secret = google_secret_manager_secret.api["dd-creem-product-id"].secret_id, version = "latest" }
#     RESEND_API_KEY       = { secret = google_secret_manager_secret.api["dd-resend-api-key"].secret_id, version = "latest" }
#     PUBLIC_URL           = { secret = google_secret_manager_secret.api["dd-public-url"].secret_id, version = "latest" }
#     DATABASE_URL         = { secret = google_secret_manager_secret.api["dd-database-url"].secret_id, version = "latest" }
#   }
# }
#
# # ── Cloud Run: Web (SvelteKit) ────────────────────────────────────────────────
#
# module "web" {
#   source = "../modules/cloud-run-service"
#
#   project_id            = var.project_id
#   location              = var.region
#   name                  = "dd-web"
#   image                 = "${var.registry_url}/diamond-departures/web:${var.dd_web_image_tag}"
#   port                  = 3000
#   memory                = "256Mi"
#   cpu                   = "1000m"
#   min_instances         = 0
#   max_instances         = 3
#   health_check_path     = "/"
#   service_account_email = google_service_account.web.email
#   allow_unauthenticated = true
#
#   env_vars = {
#     API_URL  = "https://api.diamond-departures.com"
#     NODE_ENV = "production"
#   }
#
#   secret_env_vars = {
#     PUBLIC_SUPABASE_URL      = { secret = google_secret_manager_secret.web["dd-public-supabase-url"].secret_id, version = "latest" }
#     PUBLIC_SUPABASE_ANON_KEY = { secret = google_secret_manager_secret.web["dd-public-supabase-anon-key"].secret_id, version = "latest" }
#   }
# }
#
# # ── Workload Identity (GitHub Actions CI/CD) ─────────────────────────────────
#
# module "dd_deployer" {
#   source = "../modules/workload-identity"
#
#   project_id         = var.project_id
#   service_account_id = "dd-deployer"
#   display_name       = "diamond-departures-deployer (GitHub Actions)"
#   github_repo        = "CEckelberry/diamond-departures"
#   wif_pool_name      = var.wif_pool_name
#
#   roles = [
#     "roles/run.developer",
#     "roles/artifactregistry.writer",
#     "roles/iam.serviceAccountUser",
#   ]
# }
#
# # Deployer must be able to act as the Cloud Run service accounts during deploy.
# resource "google_service_account_iam_member" "deployer_impersonate_web" {
#   service_account_id = google_service_account.web.name
#   role               = "roles/iam.serviceAccountUser"
#   member             = "serviceAccount:${module.dd_deployer.service_account_email}"
# }
#
# resource "google_service_account_iam_member" "deployer_impersonate_api" {
#   service_account_id = google_service_account.api.name
#   role               = "roles/iam.serviceAccountUser"
#   member             = "serviceAccount:${module.dd_deployer.service_account_email}"
# }
#
# # ── DNS ───────────────────────────────────────────────────────────────────────
#
# module "dd_dns" {
#   source      = "../modules/dns-zone"
#   project_id  = var.project_id
#   zone_name   = "diamond-departures-com"
#   domain      = "diamond-departures.com"
#   description = "diamond-departures.com — managed by Terraform"
# }
#
# # Cloud Run domain mappings for apex domains require A/AAAA records.
# # These are GCP's fixed Cloud Run serving IPs (same set used for cole-eckelberry.com).
# resource "google_dns_record_set" "root_a" {
#   project      = var.project_id
#   managed_zone = module.dd_dns.zone_name
#   name         = "diamond-departures.com."
#   type         = "A"
#   ttl          = 300
#   rrdatas = [
#     "216.239.32.21",
#     "216.239.34.21",
#     "216.239.36.21",
#     "216.239.38.21",
#   ]
# }
#
# resource "google_dns_record_set" "root_aaaa" {
#   project      = var.project_id
#   managed_zone = module.dd_dns.zone_name
#   name         = "diamond-departures.com."
#   type         = "AAAA"
#   ttl          = 300
#   rrdatas = [
#     "2001:4860:4802:32::15",
#     "2001:4860:4802:34::15",
#     "2001:4860:4802:36::15",
#     "2001:4860:4802:38::15",
#   ]
# }
#
# resource "google_dns_record_set" "api_cname" {
#   project      = var.project_id
#   managed_zone = module.dd_dns.zone_name
#   name         = "api.diamond-departures.com."
#   type         = "CNAME"
#   ttl          = 300
#   rrdatas      = ["ghs.googlehosted.com."]
# }
