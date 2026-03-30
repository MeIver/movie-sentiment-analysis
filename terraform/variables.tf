# 输入变量定义

variable "aws_region" {
  description = "AWS 区域"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "项目名称"
  type        = string
  default     = "movie-sentiment"
}

variable "environment" {
  description = "环境名称 (development, staging, production)"
  type        = string
  default     = "development"

  validation {
    condition     = contains(["development", "staging", "production"], var.environment)
    error_message = "环境名称必须是 development, staging, 或 production."
  }
}

variable "desired_count" {
  description = "ECS 服务期望实例数"
  type        = number
  default     = 2

  validation {
    condition     = var.desired_count >= 1 && var.desired_count <= 10
    error_message = "实例数必须在 1 到 10 之间."
  }
}

variable "instance_size" {
  description = "ECS 任务大小"
  type        = object({
    cpu    = string
    memory = string
  })
  default = {
    cpu    = "256"
    memory = "512"
  }
}
