variable "project" { type = string }
variable "environment" { type = string }
variable "gcp_project_id" { type = string }
variable "gcp_region" { type = string }
variable "secret_ids" { type = map(string) }
variable "image_tag" {
  type    = string
  default = "latest"
}

locals {
  service_name = "${var.project}-${var.environment}"
  image        = "${var.gcp_region}-docker.pkg.dev/${var.gcp_project_id}/${var.project}/app:${var.image_tag}"
}

resource "google_project_service" "apis" {
  for_each = toset([
    "run.googleapis.com",
    "artifactregistry.googleapis.com",
    "secretmanager.googleapis.com",
    "iam.googleapis.com"
  ])
  service            = each.value
  disable_on_destroy = false
}

resource "google_artifact_registry_repository" "app" {
  location      = var.gcp_region
  repository_id = var.project
  format        = "DOCKER"
  depends_on    = [google_project_service.apis]
}

resource "google_service_account" "run" {
  account_id   = "${var.project}-${var.environment}-run"
  display_name = "iamjossi bank Cloud Run"
  depends_on   = [google_project_service.apis]
}

resource "google_secret_manager_secret_iam_member" "run_access" {
  for_each  = var.secret_ids
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_service_account.run.email}"
}

resource "google_cloud_run_v2_service" "app" {
  name                = local.service_name
  location            = var.gcp_region
  ingress             = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
  deletion_protection = false
  depends_on          = [google_project_service.apis]

  template {
    service_account = google_service_account.run.email
    scaling {
      min_instance_count = 0
      max_instance_count = 2
    }
    containers {
      image = local.image
      ports { container_port = 8080 }
      resources {
        limits = { cpu = "1", memory = "512Mi" }
      }
      env {
        name  = "PRIMARY_CLOUD"
        value = "GCP"
      }
      dynamic "env" {
        for_each = { for k, v in var.secret_ids : k => v if k != "PRIMARY_CLOUD" }
        content {
          name = env.key
          value_source {
            secret_key_ref {
              secret  = env.value
              version = "latest"
            }
          }
        }
      }
      startup_probe {
        http_get { path = "/health" }
        initial_delay_seconds = 5
        period_seconds        = 5
        failure_threshold     = 6
      }
      liveness_probe {
        http_get { path = "/health" }
        period_seconds = 30
      }
    }
  }

  traffic {
    percent = 100
    type    = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
  }
}

resource "google_cloud_run_v2_service_iam_member" "public" {
  name     = google_cloud_run_v2_service.app.name
  location = var.gcp_region
  role     = "roles/run.invoker"
  member   = "allUsers"
}

variable "domain_name" { type = string }

resource "google_project_service" "lb_apis" {
  for_each = toset([
    "compute.googleapis.com",
    "certificatemanager.googleapis.com"
  ])
  service            = each.value
  disable_on_destroy = false
}

resource "google_compute_global_address" "lb" {
  name       = "${var.project}-${var.environment}-lb"
  depends_on = [google_project_service.lb_apis]
}

resource "google_compute_region_network_endpoint_group" "run" {
  name                  = "${var.project}-${var.environment}-neg"
  region                = var.gcp_region
  network_endpoint_type = "SERVERLESS"
  cloud_run {
    service = google_cloud_run_v2_service.app.name
  }
  depends_on = [google_project_service.lb_apis]
}

resource "google_compute_backend_service" "run" {
  name                  = "${var.project}-${var.environment}-backend"
  protocol              = "HTTPS"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  backend {
    group = google_compute_region_network_endpoint_group.run.id
  }
  depends_on = [google_project_service.lb_apis]
}

resource "google_compute_url_map" "run" {
  name            = "${var.project}-${var.environment}-urlmap"
  default_service = google_compute_backend_service.run.id
}

resource "google_certificate_manager_dns_authorization" "bank" {
  name        = "${var.project}-${var.environment}-dnsauth"
  domain      = var.domain_name
  description = "DNS authorization for bank failover certificate"
  depends_on  = [google_project_service.lb_apis]
}

resource "google_certificate_manager_certificate" "bank" {
  name = "${var.project}-${var.environment}-cert"
  managed {
    domains            = [var.domain_name]
    dns_authorizations = [google_certificate_manager_dns_authorization.bank.id]
  }
  depends_on = [google_project_service.lb_apis]
}

resource "google_certificate_manager_certificate_map" "bank" {
  name       = "${var.project}-${var.environment}-certmap"
  depends_on = [google_project_service.lb_apis]
}

resource "google_certificate_manager_certificate_map_entry" "bank" {
  name         = "${var.project}-${var.environment}-certentry"
  map          = google_certificate_manager_certificate_map.bank.name
  certificates = [google_certificate_manager_certificate.bank.id]
  hostname     = var.domain_name
}

resource "google_compute_target_https_proxy" "run" {
  name            = "${var.project}-${var.environment}-proxy"
  url_map         = google_compute_url_map.run.id
  certificate_map = "//certificatemanager.googleapis.com/${google_certificate_manager_certificate_map.bank.id}"
}

resource "google_compute_global_forwarding_rule" "run" {
  name                  = "${var.project}-${var.environment}-fr"
  target                = google_compute_target_https_proxy.run.id
  ip_address            = google_compute_global_address.lb.address
  port_range            = "443"
  load_balancing_scheme = "EXTERNAL_MANAGED"
}
