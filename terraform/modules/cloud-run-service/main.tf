resource "google_cloud_run_v2_service" "this" {
  project  = var.project_id
  name     = var.name
  location = var.location

  deletion_protection = false

  # Optional (null = provider default, so existing services see no diff).
  ingress = var.ingress
  labels  = var.labels

  template {
    labels = var.labels

    # Cloud SQL socket at /cloudsql/<connection name>. Cloud Run v2 wants this as a
    # volume (the old run.googleapis.com/cloudsql-instances annotation is v1 only);
    # the annotation form showed up in every plan as "remove the /cloudsql mount".
    dynamic "volumes" {
      for_each = var.cloud_sql_connection_name != "" ? [1] : []
      content {
        name = "cloudsql"
        cloud_sql_instance {
          instances = [var.cloud_sql_connection_name]
        }
      }
    }

    containers {
      image = var.image

      resources {
        limits = {
          cpu    = var.cpu
          memory = var.memory
        }
        cpu_idle          = true # only bill when serving requests
        startup_cpu_boost = var.startup_cpu_boost
      }

      dynamic "env" {
        for_each = var.env_vars
        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = var.secret_env_vars
        content {
          name = env.key
          value_source {
            secret_key_ref {
              secret  = env.value.secret
              version = env.value.version
            }
          }
        }
      }

      dynamic "volume_mounts" {
        for_each = var.cloud_sql_connection_name != "" ? [1] : []
        content {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }
      }

      ports {
        container_port = var.port
      }

      startup_probe {
        http_get {
          path = var.health_check_path
        }
        initial_delay_seconds = 5
        period_seconds        = 5
        failure_threshold     = 3
      }

      liveness_probe {
        http_get {
          path = var.health_check_path
        }
        period_seconds    = 30
        failure_threshold = 3
      }
    }

    # Direct VPC egress (only when a subnetwork is given), e.g. to reach Memorystore.
    dynamic "vpc_access" {
      for_each = var.vpc_subnetwork != "" ? [1] : []
      content {
        egress = var.vpc_egress
        network_interfaces {
          network    = var.vpc_network
          subnetwork = var.vpc_subnetwork
        }
      }
    }

    scaling {
      min_instance_count = var.min_instances
      max_instance_count = var.max_instances
    }

    service_account = var.service_account_email
  }

  traffic {
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
    percent = 100
  }

  # Each app's CI deploys new images with `gcloud run deploy`, which also stamps
  # client info and revision labels. Terraform sets the first image and owns
  # everything else; without this, every apply rolled services back to the
  # Terraform image tag (e.g. :latest).
  lifecycle {
    ignore_changes = [
      template[0].containers[0].image,
      template[0].labels,
      client,
      client_version,
      scaling,
    ]
  }
}

# Allow unauthenticated public traffic (portfolio site is public).
resource "google_cloud_run_v2_service_iam_member" "public" {
  count = var.allow_unauthenticated ? 1 : 0

  project  = var.project_id
  location = var.location
  name     = google_cloud_run_v2_service.this.name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

# Extra invokers (e.g. another service's SA calling a private service).
resource "google_cloud_run_v2_service_iam_member" "invokers" {
  for_each = toset(var.invoker_members)

  project  = var.project_id
  location = var.location
  name     = google_cloud_run_v2_service.this.name
  role     = "roles/run.invoker"
  member   = each.value
}
