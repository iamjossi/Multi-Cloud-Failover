variable "app_name" {
  type = string
}

variable "domain_name" {
  type = string
}

variable "environment" {
  type = string
}

resource "auth0_client" "app" {
  name = var.app_name

  app_type                = "regular_web"
  oidc_conformant         = true
  callbacks               = ["https://${var.domain_name}/callback"]
  allowed_logout_urls     = ["https://${var.domain_name}"]
  web_origins             = ["https://${var.domain_name}"]
  grant_types             = ["authorization_code", "refresh_token"]
}

resource "auth0_resource_server" "api" {
  name       = "${var.app_name}-api"
  identifier = "https://${var.domain_name}"
}