output "project_id" {
  value = mongodbatlas_project.this.id
}

output "mongodb_uri" {
  sensitive = true
  value = replace(
    mongodbatlas_cluster.this.connection_strings[0].standard,
    "mongodb://",
    "mongodb://${mongodbatlas_database_user.app.username}:${random_password.db.result}@"
  )
}
