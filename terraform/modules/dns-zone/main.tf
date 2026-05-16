resource "google_dns_managed_zone" "this" {
  project     = var.project_id
  name        = var.zone_name
  dns_name    = "${var.domain}."
  description = var.description
  visibility  = "public"
}

# A-record pointing domain root to Cloud Run via a load balancer IP.
# Cloud Run custom domains use CNAME records; the root (@) requires ALIAS / ANAME.
# GCP Cloud DNS doesn't support ALIAS natively, so we use the LB IP here.
# If using Firebase Hosting or direct Cloud Run custom domains, replace with
# the CNAME / A records Google provides after domain verification.
resource "google_dns_record_set" "root_cname" {
  count = var.cloud_run_cname != "" ? 1 : 0

  project      = var.project_id
  managed_zone = google_dns_managed_zone.this.name
  name         = "${var.domain}."
  type         = "CNAME"
  ttl          = 300
  rrdatas      = ["${var.cloud_run_cname}."]
}

resource "google_dns_record_set" "www_cname" {
  count = var.cloud_run_cname != "" ? 1 : 0

  project      = var.project_id
  managed_zone = google_dns_managed_zone.this.name
  name         = "www.${var.domain}."
  type         = "CNAME"
  ttl          = 300
  rrdatas      = ["${var.domain}."]
}

resource "google_dns_record_set" "api_cname" {
  count = var.api_cloud_run_cname != "" ? 1 : 0

  project      = var.project_id
  managed_zone = google_dns_managed_zone.this.name
  name         = "api.${var.domain}."
  type         = "CNAME"
  ttl          = 300
  rrdatas      = ["${var.api_cloud_run_cname}."]
}
