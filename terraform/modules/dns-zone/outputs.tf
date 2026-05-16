output "zone_name" {
  value = google_dns_managed_zone.this.name
}

output "name_servers" {
  description = "Delegate your domain to these NS records at your registrar"
  value       = google_dns_managed_zone.this.name_servers
}
