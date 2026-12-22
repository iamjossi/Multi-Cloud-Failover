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
