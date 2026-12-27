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

  app_type            = "regular_web"
  oidc_conformant     = true
  callbacks           = ["https://${var.domain_name}/callback"]
  allowed_logout_urls = ["https://${var.domain_name}"]
  web_origins         = ["https://${var.domain_name}"]
  grant_types         = ["authorization_code", "refresh_token"]
}

resource "auth0_resource_server" "api" {
  name       = "${var.app_name}-api"
  identifier = "https://${var.domain_name}"
}
resource "auth0_client" "spa" {
  name = "${var.app_name}-spa"

  app_type            = "spa"
  oidc_conformant     = true
  callbacks           = ["https://${var.domain_name}", "http://localhost:8080"]
  allowed_logout_urls = ["https://${var.domain_name}", "http://localhost:8080"]
  web_origins         = ["https://${var.domain_name}", "http://localhost:8080"]
  allowed_origins     = ["https://${var.domain_name}", "http://localhost:8080"]
  grant_types         = ["authorization_code", "refresh_token"]

  jwt_configuration {
    alg = "RS256"
  }
}

resource "auth0_action" "require_verified_email" {
  name    = "require-verified-email"
  runtime = "node22"
  deploy  = true
  code    = <<-EOT
    exports.onExecutePostLogin = async (event, api) => {
      if (event.user.email && !event.user.email_verified) {
        api.access.deny("Please verify your email before accessing iamjossi bank.");
      }
    };
  EOT

  supported_triggers {
    id      = "post-login"
    version = "v3"
  }
}

resource "auth0_trigger_actions" "post_login" {
  trigger = "post-login"
  actions {
    id           = auth0_action.require_verified_email.id
    display_name = auth0_action.require_verified_email.name
  }
}

