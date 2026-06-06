# Diamond Departures Infrastructure Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Provision the shared `portfolio-db` Cloud SQL instance and all Diamond Departures GCP resources (Cloud Run ×2, Secret Manager, DNS, Workload Identity) inside the existing `portfolio-iac` Terraform repo.

**Architecture:** The existing root workspace (`terraform/`) gains a new `cloud-sql` module and two database resources. A new isolated workspace (`terraform/diamond-departures/`) provisions all DD-specific resources and references the shared DB connection name as a variable. All resources land in GCP project `exalted-kit-496514-s1`, region `us-west1`.

**Tech Stack:** Terraform >= 1.9, Google provider ~> 6.0, GCS backend (`coleeckelberry-tfstate`), existing reusable modules (`cloud-run-service`, `dns-zone`, `workload-identity`).

---

## Prerequisites

Before running any `terraform init` or `validate`, ensure you're authenticated:

```bash
gcloud auth application-default login
```

All `terraform` commands that require the GCS backend also need read access to `gs://coleeckelberry-tfstate`.

---

## File Map

**New files:**
- `terraform/modules/cloud-sql/main.tf`
- `terraform/modules/cloud-sql/variables.tf`
- `terraform/modules/cloud-sql/outputs.tf`
- `terraform/diamond-departures/backend.tf`
- `terraform/diamond-departures/variables.tf`
- `terraform/diamond-departures/outputs.tf`
- `terraform/diamond-departures/main.tf`
- `terraform/diamond-departures/terraform.tfvars.example`

**Modified files:**
- `terraform/modules/cloud-run-service/main.tf` — add Cloud SQL annotation support
- `terraform/modules/cloud-run-service/variables.tf` — add `cloud_sql_connection_name` variable
- `terraform/main.tf` — add Cloud SQL module + databases + users
- `terraform/variables.tf` — add `dd_db_password`, `bakeoff_db_password`
- `terraform/outputs.tf` — add `portfolio_db_connection_name`

---

## Task 1: New `modules/cloud-sql/` module

**Files:**
- Create: `terraform/modules/cloud-sql/main.tf`
- Create: `terraform/modules/cloud-sql/variables.tf`
- Create: `terraform/modules/cloud-sql/outputs.tf`

- [ ] **Step 1: Create `terraform/modules/cloud-sql/variables.tf`**

```hcl
variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "name" {
  type        = string
  description = "Cloud SQL instance name, e.g. 'portfolio-db'"
}

variable "tier" {
  type        = string
  description = "Machine type, e.g. db-f1-micro"
  default     = "db-f1-micro"
}

variable "postgres_version" {
  type    = string
  default = "POSTGRES_15"
}
```

- [ ] **Step 2: Create `terraform/modules/cloud-sql/main.tf`**

```hcl
resource "google_project_service" "sqladmin" {
  project            = var.project_id
  service            = "sqladmin.googleapis.com"
  disable_on_destroy = false
}

resource "google_sql_database_instance" "this" {
  project          = var.project_id
  name             = var.name
  region           = var.region
  database_version = var.postgres_version

  deletion_protection = true

  depends_on = [google_project_service.sqladmin]

  settings {
    tier = var.tier

    backup_configuration {
      enabled    = true
      start_time = "03:00"
    }

    ip_configuration {
      ipv4_enabled = true
    }
  }
}
```

- [ ] **Step 3: Create `terraform/modules/cloud-sql/outputs.tf`**

```hcl
output "instance_name" {
  description = "Cloud SQL instance name"
  value       = google_sql_database_instance.this.name
}

output "connection_name" {
  description = "project:region:instance — use in Cloud Run cloudsql-instances annotation"
  value       = google_sql_database_instance.this.connection_name
}
```

- [ ] **Step 4: Format and validate**

```bash
cd /path/to/portfolio-iac
terraform fmt -recursive terraform/modules/cloud-sql/
terraform -chdir=terraform init -backend=false
terraform -chdir=terraform validate
```

Expected: `Success! The configuration is valid.`

- [ ] **Step 5: Commit**

```bash
git add terraform/modules/cloud-sql/
git commit -m "feat(tf): add cloud-sql module for shared portfolio-db instance"
```

---

## Task 2: Update `cloud-run-service` module for Cloud SQL support

**Files:**
- Modify: `terraform/modules/cloud-run-service/variables.tf`
- Modify: `terraform/modules/cloud-run-service/main.tf`

- [ ] **Step 1: Add variable to `terraform/modules/cloud-run-service/variables.tf`**

Append to the end of the file:

```hcl
variable "cloud_sql_connection_name" {
  type        = string
  description = "Cloud SQL connection name for Auth Proxy (project:region:instance). Empty = no Cloud SQL."
  default     = ""
}
```

- [ ] **Step 2: Add Cloud SQL annotation to `terraform/modules/cloud-run-service/main.tf`**

In the `template` block, add an `annotations` block as the first item. The current `template {` line starts the block — add the annotation immediately after it:

Find:
```hcl
  template {
    containers {
```

Replace with:
```hcl
  template {
    annotations = var.cloud_sql_connection_name != "" ? {
      "run.googleapis.com/cloudsql-instances" = var.cloud_sql_connection_name
    } : {}

    containers {
```

- [ ] **Step 3: Validate**

```bash
terraform fmt -recursive terraform/modules/cloud-run-service/
terraform -chdir=terraform validate
```

Expected: `Success! The configuration is valid.`

- [ ] **Step 4: Commit**

```bash
git add terraform/modules/cloud-run-service/
git commit -m "feat(tf): add optional Cloud SQL Auth Proxy support to cloud-run-service module"
```

---

## Task 3: Add `portfolio-db` to the root workspace

**Files:**
- Modify: `terraform/main.tf`
- Modify: `terraform/variables.tf`
- Modify: `terraform/outputs.tf`

- [ ] **Step 1: Add Cloud SQL block to `terraform/main.tf`**

Append to the end of `terraform/main.tf`:

```hcl
# ── Shared Postgres instance ──────────────────────────────────────────────────

module "portfolio_db" {
  source     = "./modules/cloud-sql"
  project_id = var.project_id
  region     = var.region
  name       = "portfolio-db"
  tier       = "db-f1-micro"
}

# Diamond Departures database + user
resource "google_sql_database" "diamond_departures" {
  project  = var.project_id
  instance = module.portfolio_db.instance_name
  name     = "diamond_departures"
}

resource "google_sql_user" "diamond_departures" {
  project  = var.project_id
  instance = module.portfolio_db.instance_name
  name     = "dd"
  password = var.dd_db_password
}

# Backend Bakeoff database + user (stub — wired up in the bakeoff workspace)
resource "google_sql_database" "bakeoff" {
  project  = var.project_id
  instance = module.portfolio_db.instance_name
  name     = "bakeoff"
}

resource "google_sql_user" "bakeoff" {
  project  = var.project_id
  instance = module.portfolio_db.instance_name
  name     = "bakeoff"
  password = var.bakeoff_db_password
}
```

- [ ] **Step 2: Add password variables to `terraform/variables.tf`**

Append to the end of `terraform/variables.tf`:

```hcl
variable "dd_db_password" {
  type        = string
  sensitive   = true
  description = "Password for the 'dd' Postgres user in the diamond_departures database"
}

variable "bakeoff_db_password" {
  type        = string
  sensitive   = true
  description = "Password for the 'bakeoff' Postgres user in the bakeoff database"
}
```

- [ ] **Step 3: Add connection name output to `terraform/outputs.tf`**

Append to the end of `terraform/outputs.tf`:

```hcl
output "portfolio_db_connection_name" {
  description = "Pass into diamond-departures and bakeoff workspaces as var.portfolio_db_connection_name"
  value       = module.portfolio_db.connection_name
}
```

- [ ] **Step 4: Validate**

```bash
terraform fmt terraform/main.tf terraform/variables.tf terraform/outputs.tf
terraform -chdir=terraform validate
```

Expected: `Success! The configuration is valid.`

- [ ] **Step 5: Commit**

```bash
git add terraform/main.tf terraform/variables.tf terraform/outputs.tf
git commit -m "feat(tf): add portfolio-db Cloud SQL instance with diamond_departures and bakeoff databases"
```

---

## Task 4: Scaffold the `diamond-departures` workspace

**Files:**
- Create: `terraform/diamond-departures/backend.tf`
- Create: `terraform/diamond-departures/variables.tf`
- Create: `terraform/diamond-departures/outputs.tf`
- Create: `terraform/diamond-departures/main.tf` (empty)
- Create: `terraform/diamond-departures/terraform.tfvars.example`

- [ ] **Step 1: Create `terraform/diamond-departures/backend.tf`**

```hcl
terraform {
  required_version = ">= 1.9"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }

  backend "gcs" {
    bucket = "coleeckelberry-tfstate"
    prefix = "diamond-departures/state"
  }
}

provider "google" {
  project               = var.project_id
  region                = var.region
  user_project_override = true
  billing_project       = var.project_id
}
```

- [ ] **Step 2: Create `terraform/diamond-departures/variables.tf`**

```hcl
variable "project_id" {
  type    = string
  default = "exalted-kit-496514-s1"
}

variable "region" {
  type    = string
  default = "us-west1"
}

variable "wif_pool_name" {
  type        = string
  description = "Full WIF pool resource name from bootstrap"
  default     = "projects/651289856798/locations/global/workloadIdentityPools/github-pool"
}

variable "portfolio_db_connection_name" {
  type        = string
  description = "Cloud SQL connection name from root workspace output (project:region:instance)"
}

variable "registry_url" {
  type        = string
  description = "Artifact Registry base URL"
  default     = "us-west1-docker.pkg.dev/exalted-kit-496514-s1/portfolio"
}

variable "dd_web_image_tag" {
  type    = string
  default = "latest"
}

variable "dd_api_image_tag" {
  type    = string
  default = "latest"
}

variable "web_cname_target" {
  type        = string
  default     = ""
  description = "CNAME target for diamond-departures.com root (from Cloud Run domain mapping). Set after first apply."
}

variable "api_cname_target" {
  type        = string
  default     = ""
  description = "CNAME target for api.diamond-departures.com (from Cloud Run domain mapping). Set after first apply."
}
```

- [ ] **Step 3: Create `terraform/diamond-departures/outputs.tf`**

```hcl
output "dd_web_url" {
  description = "Cloud Run *.run.app URL for the web service"
  value       = module.web.url
}

output "dd_api_url" {
  description = "Cloud Run *.run.app URL for the API service"
  value       = module.api.url
}

output "dd_dns_name_servers" {
  description = "Point diamond-departures.com at these NS records in Namecheap"
  value       = module.dd_dns.name_servers
}

output "dd_deployer_sa_email" {
  description = "Set as GCP_SA_EMAIL secret in the diamond-departures GitHub repo"
  value       = module.dd_deployer.service_account_email
}

output "wif_provider_name" {
  description = "Set as GCP_WORKLOAD_IDENTITY_PROVIDER secret in the diamond-departures GitHub repo"
  value       = "projects/651289856798/locations/global/workloadIdentityPools/github-pool/providers/github-provider"
}
```

- [ ] **Step 4: Create empty `terraform/diamond-departures/main.tf`**

```hcl
# Diamond Departures — app-specific GCP resources.
# See docs/specs/2026-06-06-diamond-departures-infra-design.md
```

- [ ] **Step 5: Create `terraform/diamond-departures/terraform.tfvars.example`**

```hcl
# Copy to terraform.tfvars and fill in values.
# Get portfolio_db_connection_name from:
#   terraform -chdir=../terraform output portfolio_db_connection_name

portfolio_db_connection_name = "exalted-kit-496514-s1:us-west1:portfolio-db"
```

- [ ] **Step 6: Initialize and validate the new workspace**

```bash
terraform -chdir=terraform/diamond-departures init
terraform -chdir=terraform/diamond-departures validate
```

Expected: `Success! The configuration is valid.`

- [ ] **Step 7: Commit**

```bash
git add terraform/diamond-departures/
git commit -m "feat(tf): scaffold diamond-departures workspace"
```

---

## Task 5: Service accounts + IAM

**Files:**
- Modify: `terraform/diamond-departures/main.tf`

- [ ] **Step 1: Add service accounts and IAM to `main.tf`**

Replace the comment-only `main.tf` with:

```hcl
# Diamond Departures — app-specific GCP resources.
# See docs/specs/2026-06-06-diamond-departures-infra-design.md

# ── Service accounts ─────────────────────────────────────────────────────────

resource "google_service_account" "web" {
  project      = var.project_id
  account_id   = "dd-web"
  display_name = "Diamond Departures web (Cloud Run)"
}

resource "google_service_account" "api" {
  project      = var.project_id
  account_id   = "dd-api"
  display_name = "Diamond Departures API (Cloud Run)"
}

# dd-api needs to connect to Cloud SQL via Auth Proxy.
resource "google_project_iam_member" "api_cloudsql" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.api.email}"
}

# dd-api needs to read Secret Manager secrets at runtime.
resource "google_project_iam_member" "api_secret_accessor" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.api.email}"
}
```

- [ ] **Step 2: Validate**

```bash
terraform fmt terraform/diamond-departures/main.tf
terraform -chdir=terraform/diamond-departures validate
```

Expected: `Success! The configuration is valid.`

- [ ] **Step 3: Commit**

```bash
git add terraform/diamond-departures/main.tf
git commit -m "feat(tf/dd): service accounts and IAM for dd-web and dd-api"
```

---

## Task 6: Secret Manager secrets

**Files:**
- Modify: `terraform/diamond-departures/main.tf`

- [ ] **Step 1: Add Secret Manager resources to `main.tf`**

Append to `terraform/diamond-departures/main.tf`:

```hcl
# ── Secret Manager ───────────────────────────────────────────────────────────

resource "google_project_service" "secretmanager" {
  project            = var.project_id
  service            = "secretmanager.googleapis.com"
  disable_on_destroy = false
}

locals {
  # Secrets consumed by dd-api (FastAPI).
  api_secret_names = toset([
    "dd-supabase-jwt-secret",
    "dd-creem-api-key",
    "dd-creem-webhook-secret",
    "dd-creem-product-id",
    "dd-resend-api-key",
    "dd-public-url",
    "dd-database-url",
  ])

  # Secrets consumed by dd-web (SvelteKit).
  web_secret_names = toset([
    "dd-public-supabase-url",
    "dd-public-supabase-anon-key",
  ])
}

resource "google_secret_manager_secret" "api" {
  for_each  = local.api_secret_names
  project   = var.project_id
  secret_id = each.value

  replication {
    auto {}
  }

  depends_on = [google_project_service.secretmanager]
}

resource "google_secret_manager_secret" "web" {
  for_each  = local.web_secret_names
  project   = var.project_id
  secret_id = each.value

  replication {
    auto {}
  }

  depends_on = [google_project_service.secretmanager]
}

# dd-web has project-level secretAccessor via dd-api's binding; give it
# per-secret access to only the two secrets it actually needs.
resource "google_secret_manager_secret_iam_member" "web_accessor" {
  for_each  = local.web_secret_names
  project   = var.project_id
  secret_id = google_secret_manager_secret.web[each.key].secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.web.email}"
}
```

- [ ] **Step 2: Validate**

```bash
terraform fmt terraform/diamond-departures/main.tf
terraform -chdir=terraform/diamond-departures validate
```

Expected: `Success! The configuration is valid.`

- [ ] **Step 3: Commit**

```bash
git add terraform/diamond-departures/main.tf
git commit -m "feat(tf/dd): Secret Manager secrets for api and web services"
```

---

## Task 7: Cloud Run services

**Files:**
- Modify: `terraform/diamond-departures/main.tf`

- [ ] **Step 1: Add Cloud Run services to `main.tf`**

Append to `terraform/diamond-departures/main.tf`:

```hcl
# ── Cloud Run: API (FastAPI) ──────────────────────────────────────────────────

module "api" {
  source = "../modules/cloud-run-service"

  project_id                = var.project_id
  location                  = var.region
  name                      = "dd-api"
  image                     = "${var.registry_url}/diamond-departures/api:${var.dd_api_image_tag}"
  port                      = 8080
  memory                    = "512Mi"
  cpu                       = "1000m"
  min_instances             = 0
  max_instances             = 3
  health_check_path         = "/api/health"
  service_account_email     = google_service_account.api.email
  allow_unauthenticated     = true
  cloud_sql_connection_name = var.portfolio_db_connection_name

  secret_env_vars = {
    SUPABASE_JWT_SECRET  = { secret = google_secret_manager_secret.api["dd-supabase-jwt-secret"].secret_id, version = "latest" }
    CREEM_API_KEY        = { secret = google_secret_manager_secret.api["dd-creem-api-key"].secret_id, version = "latest" }
    CREEM_WEBHOOK_SECRET = { secret = google_secret_manager_secret.api["dd-creem-webhook-secret"].secret_id, version = "latest" }
    CREEM_PRODUCT_ID     = { secret = google_secret_manager_secret.api["dd-creem-product-id"].secret_id, version = "latest" }
    RESEND_API_KEY       = { secret = google_secret_manager_secret.api["dd-resend-api-key"].secret_id, version = "latest" }
    PUBLIC_URL           = { secret = google_secret_manager_secret.api["dd-public-url"].secret_id, version = "latest" }
    DATABASE_URL         = { secret = google_secret_manager_secret.api["dd-database-url"].secret_id, version = "latest" }
  }
}

# ── Cloud Run: Web (SvelteKit) ────────────────────────────────────────────────

module "web" {
  source = "../modules/cloud-run-service"

  project_id            = var.project_id
  location              = var.region
  name                  = "dd-web"
  image                 = "${var.registry_url}/diamond-departures/web:${var.dd_web_image_tag}"
  port                  = 3000
  memory                = "256Mi"
  cpu                   = "1000m"
  min_instances         = 0
  max_instances         = 3
  health_check_path     = "/"
  service_account_email = google_service_account.web.email
  allow_unauthenticated = true

  env_vars = {
    API_URL  = "https://api.diamond-departures.com"
    NODE_ENV = "production"
  }

  secret_env_vars = {
    PUBLIC_SUPABASE_URL      = { secret = google_secret_manager_secret.web["dd-public-supabase-url"].secret_id, version = "latest" }
    PUBLIC_SUPABASE_ANON_KEY = { secret = google_secret_manager_secret.web["dd-public-supabase-anon-key"].secret_id, version = "latest" }
  }
}
```

- [ ] **Step 2: Validate**

```bash
terraform fmt terraform/diamond-departures/main.tf
terraform -chdir=terraform/diamond-departures validate
```

Expected: `Success! The configuration is valid.`

- [ ] **Step 3: Commit**

```bash
git add terraform/diamond-departures/main.tf
git commit -m "feat(tf/dd): Cloud Run services for dd-api and dd-web"
```

---

## Task 8: Workload Identity for GitHub Actions

**Files:**
- Modify: `terraform/diamond-departures/main.tf`

- [ ] **Step 1: Add Workload Identity to `main.tf`**

Append to `terraform/diamond-departures/main.tf`:

```hcl
# ── Workload Identity (GitHub Actions CI/CD) ─────────────────────────────────

module "dd_deployer" {
  source = "../modules/workload-identity"

  project_id         = var.project_id
  service_account_id = "dd-deployer"
  display_name       = "diamond-departures-deployer (GitHub Actions)"
  github_repo        = "CEckelberry/diamond-departures"
  wif_pool_name      = var.wif_pool_name

  roles = [
    "roles/run.developer",
    "roles/artifactregistry.writer",
    "roles/iam.serviceAccountUser",
  ]
}

# Deployer must be able to act as the Cloud Run service accounts during deploy.
resource "google_service_account_iam_member" "deployer_impersonate_web" {
  service_account_id = google_service_account.web.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${module.dd_deployer.service_account_email}"
}

resource "google_service_account_iam_member" "deployer_impersonate_api" {
  service_account_id = google_service_account.api.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${module.dd_deployer.service_account_email}"
}
```

- [ ] **Step 2: Validate**

```bash
terraform fmt terraform/diamond-departures/main.tf
terraform -chdir=terraform/diamond-departures validate
```

Expected: `Success! The configuration is valid.`

- [ ] **Step 3: Commit**

```bash
git add terraform/diamond-departures/main.tf
git commit -m "feat(tf/dd): Workload Identity for diamond-departures GitHub Actions deployer"
```

---

## Task 9: DNS zone and records

**Files:**
- Modify: `terraform/diamond-departures/main.tf`

- [ ] **Step 1: Add DNS zone and records to `main.tf`**

Append to `terraform/diamond-departures/main.tf`:

```hcl
# ── DNS ───────────────────────────────────────────────────────────────────────

module "dd_dns" {
  source      = "../modules/dns-zone"
  project_id  = var.project_id
  zone_name   = "diamond-departures-com"
  domain      = "diamond-departures.com"
  description = "diamond-departures.com — managed by Terraform"
}

# Cloud Run domain mappings for apex domains require A/AAAA records.
# These are GCP's fixed Cloud Run serving IPs (same set used for cole-eckelberry.com).
resource "google_dns_record_set" "root_a" {
  project      = var.project_id
  managed_zone = module.dd_dns.zone_name
  name         = "diamond-departures.com."
  type         = "A"
  ttl          = 300
  rrdatas = [
    "216.239.32.21",
    "216.239.34.21",
    "216.239.36.21",
    "216.239.38.21",
  ]
}

resource "google_dns_record_set" "root_aaaa" {
  project      = var.project_id
  managed_zone = module.dd_dns.zone_name
  name         = "diamond-departures.com."
  type         = "AAAA"
  ttl          = 300
  rrdatas = [
    "2001:4860:4802:32::15",
    "2001:4860:4802:34::15",
    "2001:4860:4802:36::15",
    "2001:4860:4802:38::15",
  ]
}

resource "google_dns_record_set" "api_cname" {
  project      = var.project_id
  managed_zone = module.dd_dns.zone_name
  name         = "api.diamond-departures.com."
  type         = "CNAME"
  ttl          = 300
  rrdatas      = ["ghs.googlehosted.com."]
}
```

- [ ] **Step 2: Validate the complete workspace**

```bash
terraform fmt terraform/diamond-departures/main.tf
terraform -chdir=terraform/diamond-departures validate
```

Expected: `Success! The configuration is valid.`

- [ ] **Step 3: Final format pass across everything**

```bash
terraform fmt -recursive terraform/
```

Expected: prints any reformatted files (or nothing if all already formatted)

- [ ] **Step 4: Commit**

```bash
git add terraform/diamond-departures/main.tf
git commit -m "feat(tf/dd): DNS zone and A/AAAA/CNAME records for diamond-departures.com"
```

---

## Post-Apply Checklist (run after `terraform apply`)

These steps happen outside Terraform after applying both workspaces.

**Root workspace:**
```bash
# Provide db passwords (use terraform.tfvars or -var flags — never commit to git)
cd terraform/
terraform apply -var="dd_db_password=<strong-password>" -var="bakeoff_db_password=<strong-password>"

# Note the connection name output
terraform output portfolio_db_connection_name
# → exalted-kit-496514-s1:us-west1:portfolio-db
```

**Diamond Departures workspace:**
```bash
cd terraform/diamond-departures/
# Create terraform.tfvars from the example, fill in connection name
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars: set portfolio_db_connection_name

terraform apply
```

**After apply, populate secrets:**
```bash
# Replace <value> with the real secret values
for secret in dd-supabase-jwt-secret dd-creem-api-key dd-creem-webhook-secret \
              dd-creem-product-id dd-resend-api-key dd-public-url dd-database-url \
              dd-public-supabase-url dd-public-supabase-anon-key; do
  echo "Setting $secret..."
  echo -n "<value>" | gcloud secrets versions add $secret --data-file=-
done
```

For `dd-database-url`, the value is:
```
postgresql://dd:<dd_db_password>@localhost/diamond_departures?host=/cloudsql/exalted-kit-496514-s1:us-west1:portfolio-db
```
(Cloud SQL Auth Proxy exposes the socket at `/cloudsql/<connection_name>`)

**Wire GitHub Actions secrets (from Terraform outputs):**
```bash
terraform output dd_deployer_sa_email   # → GCP_SA_EMAIL in diamond-departures repo
terraform output wif_provider_name      # → GCP_WORKLOAD_IDENTITY_PROVIDER in diamond-departures repo
```

**Point Namecheap nameservers:**
```bash
terraform output dd_dns_name_servers
# → ns-cloud-*.googledomains.com (4 records)
# Enter these 4 NS records in Namecheap under diamond-departures.com
```

**Create Cloud Run domain mappings:**
```bash
gcloud run domain-mappings create \
  --service dd-web \
  --domain diamond-departures.com \
  --region us-west1

gcloud run domain-mappings create \
  --service dd-api \
  --domain api.diamond-departures.com \
  --region us-west1
```

---

## Self-Review

**Spec coverage:**
- ✅ `cloud-sql` module (Task 1)
- ✅ Cloud Run Auth Proxy annotation on `cloud-run-service` module (Task 2)
- ✅ `portfolio-db` instance + diamond_departures + bakeoff databases/users in root (Task 3)
- ✅ DD workspace scaffold with correct GCS prefix (Task 4)
- ✅ `dd-web` + `dd-api` service accounts, Cloud SQL IAM, Secret Manager IAM (Task 5–6)
- ✅ All 9 secrets created (Task 6)
- ✅ Cloud Run dd-api with all 7 secrets + Cloud SQL connection (Task 7)
- ✅ Cloud Run dd-web with 2 secrets + plain env vars (Task 7)
- ✅ `dd-deployer` WIF + impersonation bindings (Task 8)
- ✅ DNS zone + A/AAAA + api CNAME (Task 9)
- ✅ Post-apply checklist covers: secret population, DATABASE_URL format, NS records, domain mappings, GitHub secrets

**Placeholder scan:** No TBDs. `<value>` and `<strong-password>` in post-apply are intentional placeholders for the engineer to fill in. ✅

**Type consistency:** `module.api`, `module.web`, `module.dd_dns`, `module.dd_deployer` — all referenced in outputs.tf match names in main.tf. `google_secret_manager_secret.api["dd-supabase-jwt-secret"]` matches keys in `local.api_secret_names`. ✅
