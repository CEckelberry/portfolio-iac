# ── Edge: global HTTPS load balancer + Cloud CDN + Cloud Armor ───────────────

resource "google_compute_global_address" "lb" {
  project = var.project_id
  name    = "fyo-lb-ip"

  depends_on = [google_project_service.apis]
}

resource "google_compute_region_network_endpoint_group" "web" {
  project               = var.project_id
  name                  = "fyo-web-neg"
  region                = var.region
  network_endpoint_type = "SERVERLESS"

  cloud_run {
    service = module.web.service_name
  }
}

resource "google_compute_backend_service" "web" {
  project               = var.project_id
  name                  = "fyo-web-backend"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  protocol              = "HTTPS"
  security_policy       = google_compute_security_policy.edge.id
  compression_mode      = "AUTOMATIC" # CDN serves brotli/gzip

  backend {
    group = google_compute_region_network_endpoint_group.web.id
  }

  # The app decides what is cacheable via Cache-Control. Anything without a
  # public Cache-Control (account pages, forms) is never cached.
  enable_cdn = true
  cdn_policy {
    cache_mode                   = "USE_ORIGIN_HEADERS"
    serve_while_stale            = 86400
    negative_caching             = true
    signed_url_cache_max_age_sec = 0

    cache_key_policy {
      include_host         = true
      include_protocol     = true
      include_query_string = true
    }
  }

  log_config {
    enable      = true
    sample_rate = var.lb_log_sample_rate
  }
}

# Pin TLS 1.2+ with modern ciphers.
resource "google_compute_ssl_policy" "modern" {
  project         = var.project_id
  name            = "fyo-ssl-modern"
  profile         = "MODERN"
  min_tls_version = "TLS_1_2"
}

resource "google_compute_managed_ssl_certificate" "main" {
  project = var.project_id
  name    = "fyo-cert"

  managed {
    domains = [var.domain, "www.${var.domain}"]
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_url_map" "https" {
  project         = var.project_id
  name            = "fyo-https"
  default_service = google_compute_backend_service.web.id

  # www.fouryearsout.org -> fouryearsout.org (one canonical host for SEO)
  host_rule {
    hosts        = ["www.${var.domain}"]
    path_matcher = "www"
  }

  path_matcher {
    name = "www"
    default_url_redirect {
      host_redirect          = var.domain
      https_redirect         = true
      redirect_response_code = "MOVED_PERMANENTLY_DEFAULT"
      strip_query            = false
    }
  }
}

resource "google_compute_target_https_proxy" "main" {
  project          = var.project_id
  name             = "fyo-https-proxy"
  url_map          = google_compute_url_map.https.id
  ssl_certificates = [google_compute_managed_ssl_certificate.main.id]
  ssl_policy       = google_compute_ssl_policy.modern.id
}

resource "google_compute_global_forwarding_rule" "https" {
  project               = var.project_id
  name                  = "fyo-https"
  ip_address            = google_compute_global_address.lb.id
  port_range            = "443"
  target                = google_compute_target_https_proxy.main.id
  load_balancing_scheme = "EXTERNAL_MANAGED"
}

# Port 80 only redirects to HTTPS.
resource "google_compute_url_map" "http_redirect" {
  project = var.project_id
  name    = "fyo-http-redirect"

  default_url_redirect {
    https_redirect         = true
    redirect_response_code = "MOVED_PERMANENTLY_DEFAULT"
    strip_query            = false
  }
}

resource "google_compute_target_http_proxy" "redirect" {
  project = var.project_id
  name    = "fyo-http-proxy"
  url_map = google_compute_url_map.http_redirect.id
}

resource "google_compute_global_forwarding_rule" "http" {
  project               = var.project_id
  name                  = "fyo-http"
  ip_address            = google_compute_global_address.lb.id
  port_range            = "80"
  target                = google_compute_target_http_proxy.redirect.id
  load_balancing_scheme = "EXTERNAL_MANAGED"
}

# ── Cloud Armor ──────────────────────────────────────────────────────────────
# Runs on cache misses only, so CDN hits are never throttled.

resource "google_compute_security_policy" "edge" {
  project     = var.project_id
  name        = "fyo-edge"
  description = "Four Years Out: WAF + per-IP rate limit"
  type        = "CLOUD_ARMOR"

  adaptive_protection_config {
    layer_7_ddos_defense_config {
      enable = true
    }
  }

  # Payment webhooks: signed by Polar and verified by the API, so skip the WAF
  # (JSON bodies can trip it) and the per-IP limit (retries come in bursts).
  rule {
    priority    = 900
    action      = "allow"
    description = "Polar webhooks"
    match {
      expr {
        expression = "request.method == 'POST' && request.path.startsWith('/api/webhooks/')"
      }
    }
  }

  rule {
    priority    = 1000
    action      = "deny(403)"
    preview     = var.waf_preview
    description = "SQL injection (OWASP CRS, sensitivity 1)"
    match {
      expr {
        expression = "evaluatePreconfiguredWaf('sqli-v33-stable', {'sensitivity': 1})"
      }
    }
  }

  rule {
    priority    = 1001
    action      = "deny(403)"
    preview     = var.waf_preview
    description = "Cross-site scripting (OWASP CRS, sensitivity 1)"
    match {
      expr {
        expression = "evaluatePreconfiguredWaf('xss-v33-stable', {'sensitivity': 1})"
      }
    }
  }

  rule {
    priority    = 1002
    action      = "deny(403)"
    preview     = var.waf_preview
    description = "Local/remote file inclusion and scanner probes"
    match {
      expr {
        expression = "evaluatePreconfiguredWaf('lfi-v33-stable', {'sensitivity': 1}) || evaluatePreconfiguredWaf('scannerdetection-v33-stable', {'sensitivity': 1})"
      }
    }
  }

  rule {
    priority    = 2000
    action      = "throttle"
    description = "Per-IP rate limit on requests that reach Cloud Run"
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
    rate_limit_options {
      conform_action = "allow"
      exceed_action  = "deny(429)"
      enforce_on_key = "IP"
      rate_limit_threshold {
        count        = var.rate_limit_per_minute
        interval_sec = 60
      }
    }
  }

  rule {
    priority    = 2147483647
    action      = "allow"
    description = "Default allow"
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
  }

  depends_on = [google_project_service.apis]
}

# ── DNS (Cloud DNS; point Namecheap's nameservers at the zone) ───────────────

module "dns" {
  source      = "../modules/dns-zone"
  project_id  = var.project_id
  zone_name   = "fouryearsout-org"
  domain      = var.domain
  description = "${var.domain}, managed by Terraform"

  depends_on = [google_project_service.apis]
}

resource "google_dns_record_set" "apex_a" {
  project      = var.project_id
  managed_zone = module.dns.zone_name
  name         = "${var.domain}."
  type         = "A"
  ttl          = 300
  rrdatas      = [google_compute_global_address.lb.address]
}

resource "google_dns_record_set" "www_a" {
  project      = var.project_id
  managed_zone = module.dns.zone_name
  name         = "www.${var.domain}."
  type         = "A"
  ttl          = 300
  rrdatas      = [google_compute_global_address.lb.address]
}

# Only Google's CAs (used by managed certs) may issue for this domain.
resource "google_dns_record_set" "caa" {
  project      = var.project_id
  managed_zone = module.dns.zone_name
  name         = "${var.domain}."
  type         = "CAA"
  ttl          = 3600
  rrdatas = [
    "0 issue \"pki.goog\"",
    "0 issue \"letsencrypt.org\"",
  ]
}

# Start DMARC in monitor mode; tighten to quarantine once mail passes SPF/DKIM.
resource "google_dns_record_set" "dmarc" {
  project      = var.project_id
  managed_zone = module.dns.zone_name
  name         = "_dmarc.${var.domain}."
  type         = "TXT"
  ttl          = 3600
  rrdatas      = ["\"v=DMARC1; p=none\""]
}

# Mail provider records (Resend / Postmark), from var.extra_dns_records.
resource "google_dns_record_set" "extra" {
  for_each = { for r in var.extra_dns_records : "${r.name}/${r.type}" => r }

  project      = var.project_id
  managed_zone = module.dns.zone_name
  name         = each.value.name == "" ? "${var.domain}." : "${each.value.name}.${var.domain}."
  type         = each.value.type
  ttl          = each.value.ttl
  rrdatas      = each.value.rrdatas
}
