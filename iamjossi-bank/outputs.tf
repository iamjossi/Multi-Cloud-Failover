output "atlas_project_id" {
  value = module.mongodb_atlas.project_id
}

output "auth0_client_id" {
  value = module.auth0.client_id
}

output "auth0_audience" {
  value = module.auth0.audience
}

output "aws_secret_arns" {
  value = module.secrets.aws_secret_arns
}

output "gcp_secret_ids" {
  value = module.secrets.gcp_secret_ids
}
output "vpc_id" {
  value = module.network_aws.vpc_id
}

output "public_subnet_ids" {
  value = module.network_aws.public_subnet_ids
}

output "private_subnet_ids" {
  value = module.network_aws.private_subnet_ids
}

output "auth0_spa_client_id" {
  value = module.auth0.spa_client_id
}

output "ecr_repository_url" { value = module.compute_aws.ecr_repository_url }
output "alb_dns_name" { value = module.compute_aws.alb_dns_name }

output "gcp_service_uri" { value = module.compute_gcp.service_uri }
output "artifact_registry_url" { value = module.compute_gcp.artifact_registry_url }

output "gcp_lb_ip" { value = module.compute_gcp.lb_ip }
output "gcp_certificate_state" { value = module.compute_gcp.certificate_state }
