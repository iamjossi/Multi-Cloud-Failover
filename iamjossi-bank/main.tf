locals {
  project = "iamjossi-bank"

  common_tags = {
    Project     = local.project
    Environment = var.environment
    ManagedBy   = "terraform"
  }
}

# -------------------------------------------------
# MongoDB Atlas: project + M0 cluster + DB user
# -------------------------------------------------
module "mongodb_atlas" {
  source = "./modules/mongodb-atlas"

  project_name = local.project
  environment  = var.environment
  org_id       = var.atlas_org_id
  aws_region   = var.aws_region
}

# -------------------------------------------------
# Auth0: Regular Web App + API for user login
# Terraform authenticates via the M2M app in tfvars
# -------------------------------------------------
module "auth0" {
  source = "./modules/auth0"

  app_name    = local.project
  domain_name = var.domain_name
  environment = var.environment
}

# -------------------------------------------------
# Secrets: same secrets in both clouds
# 【entity-AWS¦canonical_name=AWS】 Secrets Manager + 【entity-GCP¦canonical_name=GCP】 Secret Manager
# -------------------------------------------------
module "secrets" {
  source = "./modules/secrets"

  project     = local.project
  environment = var.environment
  tags        = local.common_tags

  secrets = {
    MONGODB_URI           = module.mongodb_atlas.mongodb_uri
    PRIMARY_CLOUD         = "AWS"
    AUTH0_DOMAIN          = var.auth0_domain
    AUTH0_CLIENT_ID       = module.auth0.client_id
    AUTH0_AUDIENCE        = module.auth0.audience
    GRAFANA_OTLP_ENDPOINT = var.grafana_otlp_endpoint
    GRAFANA_OTLP_TOKEN    = var.grafana_otlp_token
  }
}
module "network_aws" {
  source = "./modules/network-aws"

  project     = local.project
  environment = var.environment
  tags        = local.common_tags
}
