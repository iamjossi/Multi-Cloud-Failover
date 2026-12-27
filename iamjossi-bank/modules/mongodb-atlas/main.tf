variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "org_id" {
  type = string
}

variable "aws_region" {
  type = string
}

resource "mongodbatlas_project" "this" {
  name   = var.project_name
  org_id = var.org_id
}

resource "mongodbatlas_cluster" "this" {
  project_id                  = mongodbatlas_project.this.id
  name                        = "${var.project_name}-${var.environment}"
  provider_name               = "TENANT"
  backing_provider_name       = "AWS"
  provider_region_name        = "EU_WEST_1"
  provider_instance_size_name = "M0"
  cluster_type                = "REPLICASET"
}

resource "random_password" "db" {
  length  = 24
  special = false
}

resource "mongodbatlas_database_user" "app" {
  username           = "app"
  password           = random_password.db.result
  project_id         = mongodbatlas_project.this.id
  auth_database_name = "admin"

  roles {
    role_name     = "readWrite"
    database_name = "iamjossi_bank"
  }
}
variable "access_cidrs" {
  type    = list(string)
  default = ["0.0.0.0/0"]
}

resource "mongodbatlas_project_ip_access_list" "this" {
  for_each   = toset(var.access_cidrs)
  project_id = mongodbatlas_project.this.id
  cidr_block = each.value
  comment    = "iamjossi bank ${var.environment} app egress"
}
