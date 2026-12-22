variable "project" {
  type = string
}

variable "environment" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "secrets" {
  type      = map(string)
  sensitive = true
}

locals {
  secret_names = toset(nonsensitive(keys(var.secrets)))
}

# AWS Secrets Manager
resource "aws_secretsmanager_secret" "this" {
  for_each = local.secret_names

  name                    = "${var.project}/${var.environment}/${each.key}"
  recovery_window_in_days = var.environment == "prod" ? 7 : 0
  tags                    = var.tags
}

resource "aws_secretsmanager_secret_version" "this" {
  for_each = local.secret_names

  secret_id     = aws_secretsmanager_secret.this[each.key].id
  secret_string = var.secrets[each.key]
}

# GCP Secret Manager
resource "google_secret_manager_secret" "this" {
  for_each = local.secret_names

  secret_id = "${var.project}-${var.environment}-${lower(replace(each.key, "_", "-"))}"

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "this" {
  for_each = local.secret_names

  secret      = google_secret_manager_secret.this[each.key].id
  secret_data = var.secrets[each.key]
}
