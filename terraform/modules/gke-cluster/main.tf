resource "google_project_service" "container" {
  project            = var.project_id
  service            = "container.googleapis.com"
  disable_on_destroy = false
}

resource "google_container_cluster" "this" {
  project  = var.project_id
  name     = var.cluster_name
  location = var.location

  # Standard mode — zonal cluster qualifies for free cluster management fee (<6 nodes)
  remove_default_node_pool = true
  initial_node_count       = 1

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  # Disable Google Managed Prometheus — in-cluster Prometheus handles metrics
  monitoring_config {
    managed_prometheus {
      enabled = false
    }
  }

  # Only collect system component logs — workload logs excluded to avoid billing
  logging_config {
    enable_components = ["SYSTEM_COMPONENTS"]
  }

  deletion_protection = false

  depends_on = [google_project_service.container]
}

resource "google_container_node_pool" "spot" {
  project    = var.project_id
  cluster    = google_container_cluster.this.name
  location   = var.location
  name       = "spot-pool"
  node_count = 2

  node_config {
    machine_type = "e2-standard-2"
    spot         = true

    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform",
    ]
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }
}
