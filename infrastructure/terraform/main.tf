# Terraform 主配置文件
terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }

  # 远程状态存储（使用S3和DynamoDB）
  backend "s3" {
    bucket         = "sentiment-terraform-state"
    key            = "infrastructure/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "terraform-state-lock"
  }
}

# AWS 提供者配置
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}

# 随机字符串用于唯一命名
resource "random_string" "suffix" {
  length  = 8
  special = false
  upper   = false
}

# 调用模块
module "networking" {
  source = "./modules/networking"

  vpc_cidr           = var.vpc_cidr
  availability_zones = var.availability_zones
  environment        = var.environment
  project_name       = var.project_name
}

module "ecs" {
  source = "./modules/ecs"

  vpc_id             = module.networking.vpc_id
  private_subnet_ids = module.networking.private_subnet_ids
  public_subnet_ids  = module.networking.public_subnet_ids
  environment        = var.environment
  project_name       = var.project_name
  container_image    = var.container_image
  container_port     = var.container_port
  desired_count      = var.desired_count
  cpu                = var.cpu
  memory             = var.memory
}

module "s3" {
  source = "./modules/s3"

  bucket_name  = "${var.project_name}-${var.environment}-${random_string.suffix.result}"
  environment  = var.environment
  project_name = var.project_name
}

module "iam" {
  source = "./modules/iam"

  project_name = var.project_name
  environment  = var.environment
  s3_bucket_arn = module.s3.bucket_arn
}

module "cloudwatch" {
  source = "./modules/cloudwatch"

  project_name = var.project_name
  environment  = var.environment
  log_retention_days = var.log_retention_days
}

module "security" {
  source = "./modules/security"

  vpc_id       = module.networking.vpc_id
  environment  = var.environment
  project_name = var.project_name
  container_port = var.container_port
}

# 输出
output "vpc_id" {
  description = "VPC ID"
  value       = module.networking.vpc_id
}

output "ecs_cluster_name" {
  description = "ECS Cluster Name"
  value       = module.ecs.cluster_name
}

output "ecs_service_name" {
  description = "ECS Service Name"
  value       = module.ecs.service_name
}

output "load_balancer_dns" {
  description = "Load Balancer DNS Name"
  value       = module.ecs.load_balancer_dns
}

output "s3_bucket_name" {
  description = "S3 Bucket Name"
  value       = module.s3.bucket_name
}
