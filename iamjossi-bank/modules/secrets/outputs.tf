output "aws_secret_arns" {
  value = { for k, v in aws_secretsmanager_secret.this : k => v.arn }
}

output "gcp_secret_ids" {
  value = { for k, v in google_secret_manager_secret.this : k => v.secret_id }
}