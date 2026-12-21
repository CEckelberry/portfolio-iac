# Four Years Out (fouryearsout.org)

GCP infrastructure for [CEckelberry/fouryearsout](https://github.com/CEckelberry/fouryearsout): SvelteKit web + Rust (Axum) API, Postgres (database `fouryearsout` on the shared `portfolio-db` instance) for accounts, salary submissions, reviews and payments. Public college figures are an in-memory snapshot inside the API, so the database stays light.

Same project, region (`us-west1`), state bucket, WIF pool and Artifact Registry repo as the rest of `portfolio-iac`. State prefix: `fouryearsout/state`.

## What it creates

```
visitor ─► fouryearsout.org (Cloud DNS, A ─► global IP)
        ─► global external Application LB (HTTPS, managed cert, TLS 1.2+, :80 ─► :443, www ─► apex)
           ├─ Cloud CDN      caches whatever the app marks Cache-Control: public
           └─ Cloud Armor    OWASP WAF (preview at first), 300 req/min/IP throttle on cache misses, L7 DDoS
        ─► fyo-web  Cloud Run, ingress = load balancer only, min 1, startup CPU boost
             │  Google ID token (audience = API URL)
        ─► fyo-api  Cloud Run, private (only fyo-web can invoke), min 1, 1 GiB
             │  /cloudsql unix socket
        ─► portfolio-db (shared Cloud SQL, Postgres 15, now db-g1-small with PITR, 14 backups, Query Insights)
           database `fouryearsout`, user `fyo_api`
```

| File | Resources |
|---|---|
| `main.tf` | APIs, service accounts, data bucket, app secrets, Cloud Run web + api, GitHub deployer (WIF) |
| `database.tf` | `fouryearsout` database + `fyo_api` user on the shared `portfolio-db`, `fyo-database-url` secret |
| `edge.tf` | LB, CDN, cert, SSL policy, Cloud Armor, Cloud DNS zone + records, CAA |
| `cache.tf` | Optional Memorystore for Valkey + VPC + Direct VPC egress (`enable_valkey`, off) |
| `monitoring.tf` | Uptime check, alerts (down, 5xx, DB disk), $100 budget on `app=fouryearsout` |

Every resource carries `app=fouryearsout` (provider `default_labels`) so billing reports split it out.

## Monthly cost at idle (us-west1, list prices, Dec 2026)

| Item | ~$/mo |
|---|---|
| Load balancer forwarding rules | 18 |
| Cloud Armor (policy + 5 rules) | 10 |
| Shared `portfolio-db`: f1-micro → g1-small (in `../main.tf`) | +17 |
| Cloud Run min instances (web 1 + api 1, idle rate) | 23 |
| DNS, secrets, logs, monitoring | ~2 |
| **Total before traffic** | **~70** |

Dials: `web_min_instances`/`api_min_instances = 0` (−$23, adds cold starts), keeping `portfolio-db` on `db-f1-micro` (−$17). Traffic adds CDN egress (~$0.08/GB), Armor ($0.75/M requests) and Cloud Run request time. Valkey adds ~$25. The project-wide $50 budget in `../main.tf` will alert once this is live; raise it or accept the emails.

## First-time apply (local)

`terraform-apply.yml` only applies the root `terraform/` workspace, so this one is applied by hand. CI does run `plan` for it on every PR.

```sh
cd terraform/fouryearsout
terraform init
terraform plan        # review: ~63 resources, nothing outside fyo-*/fouryearsout*
terraform apply
```

Then:

1. **Nameservers.** `terraform output dns_name_servers`, then Namecheap ▸ fouryearsout.org ▸ Nameservers ▸ Custom DNS, paste all four. (If you use Namecheap email forwarding, it stops; add MX records here instead.)
2. **Certificate.** Google provisions it once DNS resolves to `lb_ip`. Usually 15–60 min. Check: `gcloud compute ssl-certificates describe fyo-cert --global --format='value(managed.status)'`.
3. **GitHub secrets** in `CEckelberry/fouryearsout`: `GCP_WORKLOAD_IDENTITY_PROVIDER` = `terraform output -raw wif_provider_name`, `GCP_SA_EMAIL` = `terraform output -raw deployer_sa_email`.
4. **First deploy** from the app repo (workflow below). Then pin `web_image` / `api_image` in `terraform.tfvars` so a later `apply` doesn't roll back to the hello container.
5. **App secrets** when ready: `printf '%s' "$KEY" | gcloud secrets versions add fyo-polar-access-token --data-file=-`, then add the name to `mounted_secrets` and apply. (Cloud Run refuses a revision that mounts an empty secret, which is why they're opt-in.)
6. After a week of quiet Armor logs, set `waf_preview = false`.

## API settings Terraform sets

| Env var | Source |
|---|---|
| `DATABASE_URL` | secret `fyo-database-url`, generated |
| `FYO_HASH_SALT` | secret `fyo-hash-salt`, generated (rotating it resets submission/review rate limits) |
| `FYO_ENV=production`, `FYO_SITE_URL` | fixed |
| `MAIL_FROM`, `FYO_MAIL_PROVIDER`, `FYO_PAYWALL`, `FYO_FOUNDING_CAP`, `FYO_REVIEWS_PREMODERATE` | variables, unset = app default |
| `POLAR_SERVER` (default `sandbox`), `POLAR_PRODUCT_*` | `polar_server`, `polar_products` |
| `RESEND_API_KEY` / `POSTMARK_SERVER_TOKEN`, `POLAR_ACCESS_TOKEN`, `POLAR_WEBHOOK_SECRET` | secrets you fill, then list in `mounted_secrets` |
| `FYO_GOOGLE_*`, `FYO_LINKEDIN_*`, `FYO_APPLE_*` | secrets you create with gcloud (`sign-in.tf`); providers listed in `sign_in_providers` (default `["google", "linkedin", "apple"]`) |
| `FYO_ADMIN_EMAILS` | `admin_emails` |

Polar's webhook URL is `https://fouryearsout.org/api/webhooks/polar` (the web forwards it to the private API). Cloud Armor lets POSTs to `/api/webhooks/` skip the WAF and rate limit; the API checks Polar's signature.

Mail DNS: `_dmarc` starts at `p=none`. Add Resend's MX/SPF/DKIM records through `extra_dns_records`.

Known limits: submission and review rate limits live in each API instance's memory, so with several instances they're looser. `enable_valkey` is the fix if abuse shows up.

## What the app needs (done in [fouryearsout#2](https://github.com/CEckelberry/fouryearsout/pull/2))

1. **Call the API with an ID token.** In `web/src/lib/server/api.ts` and `inbox.ts`, when `API_AUDIENCE` is set, fetch
   `http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/identity?audience=$API_AUDIENCE` (header `Metadata-Flavor: Google`), cache it ~50 min, send `Authorization: Bearer <token>`. Locally `API_AUDIENCE` is unset and nothing changes.
2. **Cache-Control.** CDN uses origin headers. Public pages: `public, max-age=300, s-maxage=86400, stale-while-revalidate=86400`. Anything per-user: `private, no-store` (the default when no header is set is not cached).
3. **Full data snapshot.** `api/Dockerfile` copies only `scorecard-sample.json`. Either copy `data/scorecard.json.gz` into the image and set `FYO_DATA`, or load from `gs://$FYO_DATA_BUCKET/scorecard.json.gz` at start (bucket already readable by fyo-api).
4. **Inbox.** `FYO_INBOX` writes a local file, which Cloud Run discards. Move it to Postgres (`DATABASE_URL` is already mounted).
5. **Migrations.** Run as a Cloud Run job from CI, e.g. `gcloud run jobs deploy fyo-migrate --image <api image> --command /fyo-api --args migrate --set-cloudsql-instances <db_connection_name> --set-secrets DATABASE_URL=fyo-database-url:latest --service-account fyo-api@… --execute-now --wait`.
6. **Health.** fyo-api probes `/healthz` (exists). fyo-web probes `/robots.txt` (exists, doesn't touch the API).

### Deploy workflow sketch (`.github/workflows/deploy.yml` in the app repo)

```yaml
on: { push: { branches: [main] } }
permissions: { contents: read, id-token: write }
env:
  IMG: us-west1-docker.pkg.dev/exalted-kit-496514-s1/portfolio/fouryearsout
jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
      - uses: google-github-actions/auth@v3
        with:
          workload_identity_provider: ${{ secrets.GCP_WORKLOAD_IDENTITY_PROVIDER }}
          service_account: ${{ secrets.GCP_SA_EMAIL }}
      - uses: google-github-actions/setup-gcloud@v2
      - run: gcloud auth configure-docker us-west1-docker.pkg.dev -q
      - run: |
          docker build -f api/Dockerfile -t $IMG/api:$GITHUB_SHA . && docker push $IMG/api:$GITHUB_SHA
          docker build -t $IMG/web:$GITHUB_SHA web && docker push $IMG/web:$GITHUB_SHA
      - run: |
          gcloud run deploy fyo-api --region us-west1 --image $IMG/api:$GITHUB_SHA
          gcloud run deploy fyo-web --region us-west1 --image $IMG/web:$GITHUB_SHA
```

## Deliberately left out (and when to add)

- **Valkey**: flip `enable_valkey` when sessions/rate limits must be shared across many API instances, or the AI matcher needs a queue. Wiring (VPC, PSC policy, egress, `VALKEY_URL`) is already written.
- **Own database instance**: once paying users or load justify it, move `fouryearsout` to a dedicated instance (Postgres 18, HA). `pg_dump`/restore or Database Migration Service; only `DATABASE_URL` changes for the app.
- **Postgres 18 on the shared instance**: an in-place major upgrade is possible but also upgrades Diamond Departures and Bakeoff; the schema runs fine on 15.
- **Staging**: none, matching the rest of this repo. Cloud Run revision tags (`--tag preview --no-traffic`) give per-PR preview URLs without new infra if wanted.
- **Email DNS (SPF/DKIM/DMARC)**: add with whichever email provider sends magic links.
- **DNSSEC**: the shared `dns-zone` module doesn't support it yet; Namecheap needs DS records too.
