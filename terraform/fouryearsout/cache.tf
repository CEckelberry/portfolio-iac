# ── Optional: Memorystore for Valkey (var.enable_valkey) ─────────────────────
# Off at launch. Turn on when we need shared state across API instances:
# sessions at scale, cross-instance rate limits for the AI matcher, job queues.
# Adds a VPC, Direct VPC egress on fyo-api, and a shared-core-nano node
# (about $23/month). Endpoint is passed to the API as VALKEY_URL.

resource "google_compute_network" "main" {
  count                   = var.enable_valkey ? 1 : 0
  project                 = var.project_id
  name                    = "fyo-vpc"
  auto_create_subnetworks = false

  depends_on = [google_project_service.apis]
}

# Cloud Run Direct VPC egress (needs at least a /26).
resource "google_compute_subnetwork" "run" {
  count                    = var.enable_valkey ? 1 : 0
  project                  = var.project_id
  name                     = "fyo-run"
  region                   = var.region
  network                  = google_compute_network.main[0].id
  ip_cidr_range            = "10.20.0.0/24"
  private_ip_google_access = true
}

# Private Service Connect endpoints for Memorystore.
resource "google_compute_subnetwork" "psc" {
  count         = var.enable_valkey ? 1 : 0
  project       = var.project_id
  name          = "fyo-psc"
  region        = var.region
  network       = google_compute_network.main[0].id
  ip_cidr_range = "10.20.1.0/24"
}

resource "google_network_connectivity_service_connection_policy" "valkey" {
  count         = var.enable_valkey ? 1 : 0
  project       = var.project_id
  name          = "fyo-valkey-psc"
  location      = var.region
  service_class = "gcp-memorystore"
  network       = google_compute_network.main[0].id

  psc_config {
    subnetworks = [google_compute_subnetwork.psc[0].id]
  }
}

resource "google_memorystore_instance" "valkey" {
  count       = var.enable_valkey ? 1 : 0
  project     = var.project_id
  instance_id = "fyo-valkey"
  location    = var.region

  mode          = "CLUSTER_DISABLED"
  node_type     = "SHARED_CORE_NANO"
  shard_count   = 1
  replica_count = 0

  authorization_mode      = "AUTH_DISABLED" # reachable only inside fyo-vpc
  transit_encryption_mode = "TRANSIT_ENCRYPTION_DISABLED"

  desired_auto_created_endpoints {
    network    = google_compute_network.main[0].id
    project_id = var.project_id
  }

  persistence_config {
    mode = "DISABLED" # cache only; Postgres is the source of truth
  }

  deletion_protection_enabled = false

  depends_on = [google_network_connectivity_service_connection_policy.valkey]
}

locals {
  # First auto-created PSC endpoint is the primary (read/write) one.
  valkey_endpoint = var.enable_valkey ? google_memorystore_instance.valkey[0].endpoints[0].connections[0].psc_auto_connection[0] : null
  valkey_host     = var.enable_valkey ? local.valkey_endpoint.ip_address : ""
  valkey_port     = var.enable_valkey ? local.valkey_endpoint.port : 0
}
