# 变量定义

variable "aws_region" {
  description = "AWS Region"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Project name"
  type        = string
  default     = "sentiment-analysis"
}

variable "environment" {
  description = "Environment (dev, staging, prod)"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "Availability zones"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b", "us-east-1c"]
}

variable "container_image" {
  description = "Docker image for the application"
  type        = string
  default     = "ghcr.io/username/movie-sentiment-analysis:latest"
}

variable "container_port" {
  description = "Container port"
  type        = number
  default     = 8000
}

variable "desired_count" {
  description = "Desired number of container instances"
  type        = number
  default     = 2
}

variable "cpu" {
  description = "CPU units for the container"
  type        = string
  default     = "512"
}

variable "memory" {
  description = "Memory for the container (MiB)"
  type        = string
  default     = "1024"
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days"
  type        = number
  default     = 30
}

variable "enable_monitoring" {
  description = "Enable monitoring and alerting"
  type        = bool
  default     = true
}

variable "auto_scaling" {
  description = "Auto scaling configuration"
  type = object({
    enabled       = bool
    min_capacity  = number
    max_capacity  = number
    target_cpu    = number
    target_memory = number
  })
  default = {
    enabled       = true
    min_capacity  = 2
    max_capacity  = 10
    target_cpu    = 70
    target_memory = 80
  }
}
