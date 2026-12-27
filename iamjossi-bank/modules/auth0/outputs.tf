output "client_id" {
  value = auth0_client.app.client_id
}

output "audience" {
  value = auth0_resource_server.api.identifier
}
output "spa_client_id" {
  value = auth0_client.spa.client_id
}
