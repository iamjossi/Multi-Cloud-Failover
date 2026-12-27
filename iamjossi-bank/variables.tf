variable "environment" {
  type    = string
  default = "dev"
}

variable "aws_region" {
  type    = string
  default = "eu-west-2"
}

variable "gcp_project_id" {
  type = string
}

variable "gcp_region" {
  type    = string
  default = "europe-west2"
}

variable "atlas_org_id" {
  type = string
}

variable "auth0_domain" {
  type = string
}

variable "route53_zone_id" {
  type = string
}

variable "domain_name" {
  type    = string
  default = "bank.iamjossi.com"
}

variable "mongodbatlas_public_key" {
  type      = string
  sensitive = true
}

variable "mongodbatlas_private_key" {
  type      = string
  sensitive = true
}

variable "auth0_client_id" {
  type      = string
  sensitive = true
}

variable "auth0_client_secret" {
  type      = string
  sensitive = true
}

variable "grafana_otlp_endpoint" {
  type = string
}

variable "grafana_otlp_token" {
  type      = string
  sensitive = true
}
variable "grafana_instance_id" {
  type      = string
  sensitive = true
}
