# Backend Bakeoff — GKE cluster + Argo CD + DNS + Workload Identity.
# See docs/specs/2026-06-06-bakeoff-gke-design.md

# ── GKE Cluster ───────────────────────────────────────────────────────────────

module "cluster" {
  source = "../modules/gke-cluster"

  project_id   = var.project_id
  location     = "us-west1-a"   # zonal = free cluster management fee (<6 nodes)
  cluster_name = "bakeoff"
}

# ── Service Account + IAM ─────────────────────────────────────────────────────

resource "google_service_account" "workload" {
  project      = var.project_id
  account_id   = "bakeoff-workload"
  display_name = "Bakeoff workload (GKE pods)"
}

resource "google_project_iam_member" "workload_cloudsql" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.workload.email}"
}

# Grant cloudsql.client directly to the GKE WI pool identity.
# In newer GKE, pods receive WI pool tokens (not impersonated GCP SA tokens),
# so the resource must be granted to the pool identity directly.
resource "google_project_iam_member" "workload_cloudsql_wi" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${var.project_id}.svc.id.goog[bakeoff/bakeoff-workload]"

  depends_on = [module.cluster]
}

# Allow GKE pods in the bakeoff namespace to impersonate this SA via Workload Identity.
# depends_on cluster: the *.svc.id.goog pool is provisioned async after cluster creation.
resource "google_service_account_iam_member" "workload_wi" {
  service_account_id = google_service_account.workload.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[bakeoff/bakeoff-workload]"

  depends_on = [module.cluster]
}

# ── Regional static IP (replaces the old manually-provisioned global IP) ─────
# After migration: delete the old global IP named "bakeoff-web-ip" via console.

resource "google_compute_address" "bakeoff_web" {
  project = var.project_id
  name    = "bakeoff-web-ip-regional"
  region  = var.region
}

# ── cert-manager (TLS via Let's Encrypt) ─────────────────────────────────────

resource "helm_release" "cert_manager" {
  name             = "cert-manager"
  repository       = "https://charts.jetstack.io"
  chart            = "cert-manager"
  version          = "v1.17.2"
  namespace        = "cert-manager"
  create_namespace = true
  timeout          = 600

  set {
    name  = "crds.enabled"
    value = "true"
  }

  set {
    name  = "startupapicheck.enabled"
    value = "false"
  }

  # GKE Autopilot blocks kube-system writes and restricts lease RBAC.
  # Single replicas have nothing to elect — disable leader election on all components.
  set {
    name  = "extraArgs[0]"
    value = "--leader-elect=false"
  }

  set {
    name  = "cainjector.extraArgs[0]"
    value = "--leader-elect=false"
  }

  set {
    name  = "nodeSelector.cloud\\.google\\.com/gke-spot"
    value = "true"
    type  = "string"
  }

  set {
    name  = "tolerations[0].key"
    value = "cloud.google.com/gke-spot"
  }

  set {
    name  = "tolerations[0].operator"
    value = "Equal"
  }

  set {
    name  = "tolerations[0].value"
    value = "true"
    type  = "string"
  }

  set {
    name  = "tolerations[0].effect"
    value = "NoSchedule"
  }

  set {
    name  = "cainjector.nodeSelector.cloud\\.google\\.com/gke-spot"
    value = "true"
    type  = "string"
  }

  set {
    name  = "cainjector.tolerations[0].key"
    value = "cloud.google.com/gke-spot"
  }

  set {
    name  = "cainjector.tolerations[0].operator"
    value = "Equal"
  }

  set {
    name  = "cainjector.tolerations[0].value"
    value = "true"
    type  = "string"
  }

  set {
    name  = "cainjector.tolerations[0].effect"
    value = "NoSchedule"
  }

  set {
    name  = "webhook.nodeSelector.cloud\\.google\\.com/gke-spot"
    value = "true"
    type  = "string"
  }

  set {
    name  = "webhook.tolerations[0].key"
    value = "cloud.google.com/gke-spot"
  }

  set {
    name  = "webhook.tolerations[0].operator"
    value = "Equal"
  }

  set {
    name  = "webhook.tolerations[0].value"
    value = "true"
    type  = "string"
  }

  set {
    name  = "webhook.tolerations[0].effect"
    value = "NoSchedule"
  }

  depends_on = [module.cluster]
}

# ── nginx ingress controller (regional NLB — replaces Global ALB) ─────────────

resource "helm_release" "nginx_ingress" {
  name             = "ingress-nginx"
  repository       = "https://kubernetes.github.io/ingress-nginx"
  chart            = "ingress-nginx"
  version          = "4.12.2"
  namespace        = "ingress-nginx"
  create_namespace = true
  timeout          = 600

  set {
    name  = "controller.service.loadBalancerIP"
    value = google_compute_address.bakeoff_web.address
  }

  set {
    name  = "controller.service.externalTrafficPolicy"
    value = "Local"
  }

  set {
    name  = "controller.nodeSelector.cloud\\.google\\.com/gke-spot"
    value = "true"
    type  = "string"
  }

  set {
    name  = "controller.tolerations[0].key"
    value = "cloud.google.com/gke-spot"
  }

  set {
    name  = "controller.tolerations[0].operator"
    value = "Equal"
  }

  set {
    name  = "controller.tolerations[0].value"
    value = "true"
    type  = "string"
  }

  set {
    name  = "controller.tolerations[0].effect"
    value = "NoSchedule"
  }

  depends_on = [module.cluster]
}

# Argo CD removed — deployments handled by kubectl apply in GitHub Actions (deploy.yml)

# ── Workload Identity (GitHub Actions) ───────────────────────────────────────

module "bakeoff_deployer" {
  source = "../modules/workload-identity"

  project_id         = var.project_id
  service_account_id = "bakeoff-deployer"
  display_name       = "bakeoff-deployer (GitHub Actions)"
  github_repo        = "CEckelberry/backend-bakeoff"
  wif_pool_name      = var.wif_pool_name

  roles = [
    "roles/artifactregistry.writer",
    "roles/container.developer",  # kubectl apply from GitHub Actions
  ]
}

# ── DNS Zone + Records ────────────────────────────────────────────────────────

module "bakeoff_dns" {
  source      = "../modules/dns-zone"
  project_id  = var.project_id
  zone_name   = "backend-bakeoff-com"
  domain      = "backend-bakeoff.com"
  description = "backend-bakeoff.com — managed by Terraform"
}

resource "google_dns_record_set" "web_a" {
  project      = var.project_id
  managed_zone = module.bakeoff_dns.zone_name
  name         = "backend-bakeoff.com."
  type         = "A"
  ttl          = 300
  rrdatas      = [google_compute_address.bakeoff_web.address]
}

resource "google_dns_record_set" "web_www_a" {
  project      = var.project_id
  managed_zone = module.bakeoff_dns.zone_name
  name         = "www.backend-bakeoff.com."
  type         = "A"
  ttl          = 300
  rrdatas      = [google_compute_address.bakeoff_web.address]
}

# ── Logging exclusion ─────────────────────────────────────────────────────────
# Stop workload container logs from being ingested into Cloud Logging (saves ~$5-10/month).
# Logs remain visible via kubectl logs; only Cloud Logging billing is affected.

resource "google_logging_project_exclusion" "bakeoff_workloads" {
  project = var.project_id
  name    = "exclude-bakeoff-workload-logs"
  filter  = "resource.type=\"k8s_container\" resource.labels.namespace_name=\"bakeoff\""
}
