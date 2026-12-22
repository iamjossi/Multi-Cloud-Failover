output "project_id" {
  value = mongodbatlas_project.this.id
}

output "mongodb_uri" {
  sensitive = true
  value = "mongodb+srv://${mongodbatlas_database_user.app.username}:${random_password.db.result}@${mongodbatlas_cluster.this.connection_strings[0].standard_srv}/iamjossi_bank?retryWrites=true&w=majority"
}