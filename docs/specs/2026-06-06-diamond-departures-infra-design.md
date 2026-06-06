# Diamond Departures Infrastructure Design

**Date:** 2026-06-06
**Scope:** Cloud Run (web + api), shared Cloud SQL instance, Secret Manager, DNS, Workload Identity — all within the existing `portfolio-iac` Terraform repo and GCP project `exalted-kit-496514-s1`.

---

## Overview

Diamond Departures runs as two Cloud Run services behind their own domains (`diamond-departures.com` and `api.diamond-departures.com`). The SvelteKit frontend proxies `/api/*` requests to the FastAPI backend via the `API_URL` env var — no path-based load balancer needed. A shared Cloud SQL Postgres instance (`portfolio-db`) is added to the existing root Terraform workspace and serves multiple portfolio apps via separate databases. The Diamond Departures app-specific resources live in a new isolated workspace at `terraform/diamond-departures/`.

---

## GCP Project

Single project for all portfolio infrastructure: `exalted-kit-496514-s1` (`us-west1`).

---

## Repo Structure

```
portfolio-iac/
├── terraform/                            ← existing root workspace
│   ├── main.tf                           ← add: Cloud SQL instance + databases/users
│   ├── variables.tf                      ← add: db password vars
│   ├── outputs.tf                        ← add: connection_name output
│   └── modules/
│       ├── artifact-registry/            ← existing
│       ├── cloud-run-service/            ← existing
│       ├── dns-zone/                     ← existing
│       ├── workload-identity/            ← existing
│       └── cloud-sql/                    ← new module
└── terraform/diamond-departures/         ← new workspace
    ├── backend.tf
    ├── main.tf
    ├── variables.tf
    └── outputs.tf
```

---

## Section 1: Shared Infrastructure (root workspace additions)

### New module: `modules/cloud-sql/`

Provisions a Cloud SQL Postgres 15 instance. Outputs `instance_name` and `connection_name` (`project:region:instance` format used by Cloud Run's Cloud SQL Auth Proxy sidecar).

**Inputs:**
| Variable | Description | Default |
|---|---|---|
| `project_id` | GCP project | — |
| `region` | GCP region | — |
| `name` | Instance name | — |
| `tier` | Machine type | `db-f1-micro` |
| `postgres_version` | Postgres version | `POSTGRES_15` |

**Outputs:** `instance_name`, `connection_name`

The module enables the `sqladmin.googleapis.com` API and sets `deletion_protection = true`.

### Additions to `terraform/main.tf`

```hcl
module "portfolio_db" {
  source     = "./modules/cloud-sql"
  project_id = var.project_id
  region     = var.region
  name       = "portfolio-db"
  tier       = "db-f1-micro"
}

# Diamond Departures
resource "google_sql_database" "diamond_departures" {
  instance = module.portfolio_db.instance_name
  name     = "diamond_departures"
}
resource "google_sql_user" "diamond_departures" {
  instance = module.portfolio_db.instance_name
  name     = "dd"
  password = var.dd_db_password
}

# Backend Bakeoff (stub — used when bakeoff workspace lands)
resource "google_sql_database" "bakeoff" {
  instance = module.portfolio_db.instance_name
  name     = "bakeoff"
}
resource "google_sql_user" "bakeoff" {
  instance = module.portfolio_db.instance_name
  name     = "bakeoff"
  password = var.bakeoff_db_password
}
```

New sensitive variables added to `variables.tf`:
- `dd_db_password` (sensitive)
- `bakeoff_db_password` (sensitive)

New output added to `outputs.tf`:
- `portfolio_db_connection_name` — the Cloud SQL connection string passed into the DD workspace as a variable

---

## Section 2: Diamond Departures Workspace

### State backend

```hcl
# terraform/diamond-departures/backend.tf
terraform {
  backend "gcs" {
    bucket = "coleeckelberry-tfstate"
    prefix = "diamond-departures/state"
  }
}
```

### Service Accounts

| Account ID | Display Name | Purpose |
|---|---|---|
| `dd-web` | Diamond Departures web (Cloud Run) | SvelteKit service identity |
| `dd-api` | Diamond Departures API (Cloud Run) | FastAPI service identity |

IAM grants on `dd-api`:
- `roles/cloudsql.client` — connect to `portfolio-db` via Cloud SQL Auth Proxy
- `roles/secretmanager.secretAccessor` — read secrets at runtime

### Secret Manager Secrets

All secrets are created as empty shells by Terraform (just the resource + IAM). Values are populated manually after `terraform apply` via `gcloud secrets versions add` or the GCP console.

| Secret name | Env var in Cloud Run | Notes |
|---|---|---|
| `dd-supabase-jwt-secret` | `SUPABASE_JWT_SECRET` | From Supabase project settings |
| `dd-creem-api-key` | `CREEM_API_KEY` | Creem dashboard |
| `dd-creem-webhook-secret` | `CREEM_WEBHOOK_SECRET` | Creem dashboard |
| `dd-creem-product-id` | `CREEM_PRODUCT_ID` | Creem dashboard |
| `dd-resend-api-key` | `RESEND_API_KEY` | resend.com |
| `dd-public-url` | `PUBLIC_URL` | `https://diamond-departures.com` |
| `dd-public-supabase-url` | `PUBLIC_SUPABASE_URL` | Supabase project URL |
| `dd-public-supabase-anon-key` | `PUBLIC_SUPABASE_ANON_KEY` | Supabase anon key |
| `dd-database-url` | `DATABASE_URL` | `postgres://dd:<pass>@localhost/diamond_departures` (localhost = Cloud SQL proxy) |

### Cloud Run Services

Both services use the existing `cloud-run-service` module.

**`dd-api` (FastAPI)**
```
name:             dd-api
image:            <registry>/diamond-departures/api:<tag>
port:             8080
memory:           512Mi
cpu:              1000m
min_instances:    0
max_instances:    3
health_check:     /api/health
service_account:  dd-api
cloud_sql_connection: <portfolio_db_connection_name>
secret_env_vars:  all 9 secrets above
```

**`dd-web` (SvelteKit)**
```
name:             dd-web
image:            <registry>/diamond-departures/web:<tag>
port:             3000
memory:           256Mi
cpu:              1000m
min_instances:    0
max_instances:    3
health_check:     /
service_account:  dd-web
env_vars:
  API_URL:                  https://api.diamond-departures.com
  PUBLIC_SUPABASE_URL:      (from secret or plain env var)
  PUBLIC_SUPABASE_ANON_KEY: (from secret or plain env var)
  NODE_ENV:                 production
```

Note: `PUBLIC_SUPABASE_URL` and `PUBLIC_SUPABASE_ANON_KEY` are technically public values (Supabase anon key is safe to expose). They can be plain `env_vars` rather than secrets. Either works.

The `cloud-run-service` module needs a minor addition to support the Cloud SQL Auth Proxy sidecar (`cloud_sql_instances` annotation on the container template). This is added as an optional variable.

### Workload Identity (GitHub Actions CI/CD)

```
module "dd_deployer" {
  source             = "../modules/workload-identity"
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
```

The deployer also needs `iam.serviceAccountUser` on both `dd-web` and `dd-api` service accounts (same pattern as the portfolio deployer).

### DNS Zone + Records

```
module "dd_dns" {
  source      = "../modules/dns-zone"
  project_id  = var.project_id
  zone_name   = "diamond-departures-com"
  domain      = "diamond-departures.com"
  description = "diamond-departures.com — managed by Terraform"
}
```

DNS records (same pattern as `cole-eckelberry.com`):
- `diamond-departures.com` A/AAAA → Cloud Run domain mapping IPs (hardcoded GCP IPs, same as portfolio)
- `api.diamond-departures.com` CNAME → `ghs.googlehosted.com.`
- TXT record for Google site verification (added after domain mapping)

After `terraform apply`, point Namecheap nameservers at the Cloud DNS NS records output by the zone.

### Outputs

- `dd_web_url` — Cloud Run `*.run.app` URL for the web service
- `dd_api_url` — Cloud Run `*.run.app` URL for the API service
- `dd_dns_name_servers` — NS records to enter in Namecheap
- `dd_deployer_sa_email` — set as `GCP_SA_EMAIL` secret in the diamond-departures GitHub repo
- `wif_provider_name` — set as `GCP_WORKLOAD_IDENTITY_PROVIDER` in GitHub repo

---

## Module Change: `cloud-run-service`

The existing module needs one optional addition to support Cloud SQL connectivity:

```hcl
variable "cloud_sql_connection_name" {
  description = "Cloud SQL connection name for Auth Proxy sidecar (project:region:instance)"
  type        = string
  default     = ""
}
```

When set, adds the `run.googleapis.com/cloudsql-instances` annotation to the service template, which enables the Cloud SQL Auth Proxy sidecar automatically. The app then connects to `localhost:5432` as if Postgres were local.

---

## Apply Order

1. `terraform/` (root) — add Cloud SQL instance + databases/users
2. `terraform/diamond-departures/` — all DD resources (depends on Cloud SQL connection name output from root, passed in as a variable)

---

## Out of Scope

- Backend Bakeoff GKE cluster (separate spec)
- Ingest Cloud Run job / Cloud Scheduler (follow-up)
- Cloud Monitoring alerting policies (follow-up)
- SSL certificate management (handled automatically by Cloud Run domain mappings)
