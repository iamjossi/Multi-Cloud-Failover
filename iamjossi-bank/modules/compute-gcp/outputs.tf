output "service_uri" { value = google_cloud_run_v2_service.app.uri }
output "artifact_registry_url" {
  value = "${var.gcp_region}-docker.pkg.dev/${var.gcp_project_id}/${var.project}"
}

output "lb_ip" { value = google_compute_global_address.lb.address }
output "dns_authorization_record" {
  value = google_certificate_manager_dns_authorization.bank.dns_resource_record
}
output "certificate_state" {
  value = google_certificate_manager_certificate.bank.managed[0].state
}
