variable "aws_region" {
  description = "AWS region for deployment"
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Environment name (dev, staging, production)"
  type        = string
  default     = "dev"
}

variable "project_name" {
  description = "Project name for resource naming"
  type        = string
  default     = "movie-sentiment"
}

variable "vpc_cidr" {
  description = "CIDR block for VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "container_image" {
  description = "Docker image URL"
  type        = string
  default     = "ghcr.io/your-org/movie-sentiment-analysis:latest"
}

variable "instance_type" {
  description = "EC2 instance type for ECS cluster"
  type        = string
  default     = "t3.medium"
}

variable "desired_count" {
  description = "Number of container instances"
  type        = number
  default     = 2
}

variable "cpu_units" {
  description = "CPU units for container"
  type        = number
  default     = 512
}

variable "memory" {
  description = "Memory for container in MB"
  type        = number
  default     = 1024
}
