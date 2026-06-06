# Backend Bakeoff — GKE cluster + Argo CD + DNS + Workload Identity.
# See docs/specs/2026-06-06-bakeoff-gke-design.md

# ── GKE Cluster ───────────────────────────────────────────────────────────────

module "cluster" {
  source = "../modules/gke-cluster"

  project_id   = var.project_id
  zone         = "${var.region}-a"
  cluster_name = "bakeoff"
  machine_type = "e2-small"
  node_count   = 2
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

# Allow GKE pods in the bakeoff namespace to impersonate this SA via Workload Identity.
resource "google_service_account_iam_member" "workload_wi" {
  service_account_id = google_service_account.workload.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[bakeoff/bakeoff-workload]"
}

# ── Argo CD (Helm) ────────────────────────────────────────────────────────────

resource "helm_release" "argocd" {
  name             = "argocd"
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = "7.8.23"
  namespace        = "argocd"
  create_namespace = true

  set {
    name  = "server.service.type"
    value = "LoadBalancer"
  }

  set {
    name  = "server.insecure"
    value = "true"
  }

  depends_on = [module.cluster]
}

# ── Argo CD Application CRD ───────────────────────────────────────────────────

resource "kubernetes_manifest" "bakeoff_app" {
  manifest = {
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name      = "bakeoff"
      namespace = "argocd"
    }
    spec = {
      project = "default"
      source = {
        repoURL        = "https://github.com/CEckelberry/backend-bakeoff"
        targetRevision = "HEAD"
        path           = "infra/k8s"
      }
      destination = {
        server    = "https://kubernetes.default.svc"
        namespace = "bakeoff"
      }
      syncPolicy = {
        automated = {
          prune    = true
          selfHeal = true
        }
      }
    }
  }

  depends_on = [helm_release.argocd]
}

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

resource "google_dns_record_set" "argocd_a" {
  count        = var.argocd_lb_ip != "" ? 1 : 0
  project      = var.project_id
  managed_zone = module.bakeoff_dns.zone_name
  name         = "argocd.backend-bakeoff.com."
  type         = "A"
  ttl          = 300
  rrdatas      = [var.argocd_lb_ip]
}
