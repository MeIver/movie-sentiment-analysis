# 输出变量定义

output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "ecs_cluster_name" {
  description = "ECS 集群名称"
  value       = aws_ecs_cluster.main.name
}

output "ecs_service_name" {
  description = "ECS 服务名称"
  value       = aws_ecs_service.api.name
}

output "alb_dns_name" {
  description = "应用负载均衡器 DNS 名称"
  value       = aws_lb.main.dns_name
}

output "ecr_repository_url" {
  description = "ECR 仓库 URL"
  value       = aws_ecr_repository.api.repository_url
}

output "models_bucket_name" {
  description = "模型存储 S3 桶名称"
  value       = aws_s3_bucket.models.bucket
}

output "cloudwatch_log_group" {
  description = "CloudWatch 日志组名称"
  value       = aws_cloudwatch_log_group.api.name
}

output "api_endpoint" {
  description = "API 服务端点"
  value       = "http://${aws_lb.main.dns_name}"
}
