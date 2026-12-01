terraform {
  required_version = ">= 1.10, < 2.0"
  backend "s3" {
    key          = "eventpass/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
  required_providers {
    aws    = { source = "hashicorp/aws", version = "~> 5.100.0" }
    random = { source = "hashicorp/random", version = "~> 3.7.0" }
  }
}

variable "region" { type = string }
variable "artifact_bucket" { type = string }
variable "lambda_key" { type = string }
variable "lambda_version" { type = string }

variable "expected_account_id" {
  type        = string
  default     = ""
  description = "Identificador opcional de la cuenta del laboratorio para prevenir despliegues en una cuenta distinta."

  validation {
    condition     = var.expected_account_id == "" || can(regex("^[0-9]{12}$", var.expected_account_id))
    error_message = "Usa 12 dígitos o deja el valor vacío."
  }
}

provider "aws" {
  region              = var.region
  allowed_account_ids = var.expected_account_id == "" ? null : [var.expected_account_id]
  default_tags {
    tags = { Project = "EventPass", Environment = "EP3" }
  }
}

locals {
  name     = "eventpass-ep3"
  services = toset(["usuarios", "eventos", "ordenes", "tickets"])
}

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_availability_zones" "available" {
  state = "available"
  filter {
    name   = "zone-type"
    values = ["availability-zone"]
  }
  dynamic "filter" {
    for_each = var.region == "us-east-1" ? [1] : []
    content {
      name   = "zone-id"
      values = ["use1-az1", "use1-az2", "use1-az4", "use1-az5", "use1-az6"]
    }
  }
}
data "aws_ssm_parameter" "ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "random_password" "app" {
  for_each = toset(concat(["jwt", "internal", "admin"],
    [for service in local.services : "db_${service}"],
  [for service in local.services : "root_${service}"]))
  length  = 48
  special = false
}

resource "aws_secretsmanager_secret" "app" {
  name_prefix = "${local.name}/app-"
}

resource "aws_secretsmanager_secret_version" "app" {
  secret_id     = aws_secretsmanager_secret.app.id
  secret_string = jsonencode({ for key, secret in random_password.app : key => secret.result })
}

resource "aws_ecr_repository" "service" {
  for_each             = local.services
  name                 = "eventpass-${each.key}"
  image_tag_mutability = "IMMUTABLE"
  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "aws_ecr_lifecycle_policy" "service" {
  for_each   = aws_ecr_repository.service
  repository = each.value.name
  policy = jsonencode({ rules = [{
    rulePriority = 1, description = "Conservar las 30 versiones recientes",
    selection    = { tagStatus = "any", countType = "imageCountMoreThan", countNumber = 30 },
    action       = { type = "expire" }
  }] })
}

output "api_url" { value = aws_apigatewayv2_api.public.api_endpoint }
output "manager_id" { value = aws_instance.node["manager"].id }
output "worker_id" { value = aws_instance.node["worker"].id }
output "manager_ip" { value = aws_instance.node["manager"].private_ip }
output "volume_id" { value = aws_ebs_volume.mysql.id }
output "queue_url" { value = aws_sqs_queue.orders.url }
output "dlq_url" { value = aws_sqs_queue.failed.url }
output "function_name" { value = aws_lambda_function.processor.function_name }
output "secret_id" { value = aws_secretsmanager_secret.app.arn }
output "registry" { value = split("/", aws_ecr_repository.service["usuarios"].repository_url)[0] }
