# portfolio-iac

Terraform + GitHub Actions infrastructure for [cole-eckelberry.com](https://cole-eckelberry.com) and the four side projects linked from it. Single GCP project, single environment, single billing account.

## Scope

| Workload | Repo | Hosting |
|---|---|---|
| Portfolio site (SvelteKit + Go API) | [`cole-resume-website`](https://github.com/CEckelberry/cole-resume-website) | Cloud Run + Cloud CDN |
| Linux Lessons from Hell | [`linux-lessons-from-hell`](https://github.com/CEckelberry/linux-lessons-from-hell) | Cloud Run (per-session container PTY proxy) |
| Backend Bake-off | [`backend-bakeoff`](https://github.com/CEckelberry/backend-bakeoff) | GKE Autopilot (warm pods for fair benchmarking) |
| Diamond Departures (**paused** 2026-12-12) | [`diamond-departures`](https://github.com/CEckelberry/diamond-departures) | Cloud Run (Go SSE backend + SvelteKit). Terraform commented out, resources left running; see `terraform/diamond-departures/paused.tf` |
| Terraplane | [`terraplane`](https://github.com/CEckelberry/terraplane) | Cloud Run (HCL parser is browser-side WASM, so the backend is thin) |
| Four Years Out ([fouryearsout.org](https://fouryearsout.org)) | [`fouryearsout`](https://github.com/CEckelberry/fouryearsout) | Cloud Run behind global LB + Cloud CDN + Cloud Armor, dedicated Cloud SQL Postgres 18. Workspace: [`terraform/fouryearsout`](terraform/fouryearsout/README.md) |

Plus shared resources: Cloud DNS zone (`cole-eckelberry.com`), Cloud SQL Postgres instance, Artifact Registry, Workload Identity Federation for each repo's GitHub Actions, Secret Manager, monitoring + uptime checks.

## Layout

```
portfolio-iac/
├── README.md                 ← you are here
├── terraform/
│   ├── main.tf               ← provider, backend, root module wiring
│   ├── variables.tf
│   ├── outputs.tf
│   ├── modules/
│   │   ├── cloud-run-service/
│   │   ├── gke-autopilot/
│   │   ├── cloud-sql/
│   │   ├── artifact-registry/
│   │   ├── workload-identity/
│   │   └── dns-zone/
│   └── _bootstrap/           ← one-time setup: GCS state bucket, project APIs, root WIF pool
├── scripts/                  ← helper bash for first-time setup, secret rotation
└── .github/workflows/        ← terraform plan on PR, apply on push to main
```

No staging / dev environment. This is one personal GCP project; everything goes straight to prod. If a change is risky, plan it locally with `terraform plan` and read the output carefully — that's the firewall.

## Conventions

- **State:** single Terraform state file in a Cloud Storage bucket with object versioning + lifecycle rules. Bucket: `coleeckelberry-tfstate`.
- **Modules:** small, single-purpose. Compose at the root level rather than building monolithic modules.
- **Secrets:** never in Terraform. Provisioned out-of-band via `gcloud secrets create` and granted to service accounts via Terraform IAM bindings.
- **Git workflow:** branch → `terraform plan` in CI on PR → review the plan → merge → `apply` runs on main. For tiny / urgent changes, applying locally is fine.
- **Per-repo WIF:** every consuming repo gets its own GitHub Actions service account with the minimum scope it needs (Cloud Run deployer for portfolio + Cloud Run-backed projects, GKE deployer + Artifact Registry writer for Bake-off, etc.).

## Status

Empty skeleton. Bootstrap + portfolio infra come first (Cloud Run for `cole-eckelberry.com`), then per-project infra as each project ships.

## Privacy

This repo is private and will remain so. The infra it describes is for personal projects; no contributor onboarding is planned.
