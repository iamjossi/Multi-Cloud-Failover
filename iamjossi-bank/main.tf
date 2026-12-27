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
# AWS Secrets Manager + GCP Secret Manager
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
    AUTH0_SPA_CLIENT_ID   = module.auth0.spa_client_id
    AUTH0_AUDIENCE        = module.auth0.audience
    GRAFANA_OTLP_ENDPOINT = var.grafana_otlp_endpoint
    GRAFANA_OTLP_TOKEN    = var.grafana_otlp_token
    GRAFANA_INSTANCE_ID   = var.grafana_instance_id
  }
}
module "network_aws" {
  source = "./modules/network-aws"

  project     = local.project
  environment = var.environment
  tags        = local.common_tags
}

module "compute_aws" {
  source = "./modules/compute-aws"

  project               = local.project
  environment           = var.environment
  tags                  = local.common_tags
  vpc_id                = module.network_aws.vpc_id
  public_subnet_ids     = module.network_aws.public_subnet_ids
  private_subnet_ids    = module.network_aws.private_subnet_ids
  alb_security_group_id = module.network_aws.alb_security_group_id
  ecs_security_group_id = module.network_aws.ecs_security_group_id
  domain_name           = var.domain_name
  route53_zone_id       = var.route53_zone_id
  secret_arns           = module.secrets.aws_secret_arns
  secondary_ip          = module.compute_gcp.lb_ip
}

module "compute_gcp" {
  source = "./modules/compute-gcp"

  project        = local.project
  environment    = var.environment
  gcp_project_id = var.gcp_project_id
  gcp_region     = var.gcp_region
  secret_ids     = module.secrets.gcp_secret_ids
  domain_name    = var.domain_name
}


resource "aws_route53_record" "gcp_cert_validation" {
  zone_id = var.route53_zone_id
  name    = module.compute_gcp.dns_authorization_record[0].name
  type    = module.compute_gcp.dns_authorization_record[0].type
  ttl     = 300
  records = [module.compute_gcp.dns_authorization_record[0].data]
}
