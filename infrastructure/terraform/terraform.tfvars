# 环境特定配置

# 开发环境
# environment = "dev"
# desired_count = 1
# cpu = "256"
# memory = "512"
# auto_scaling = {
#   enabled       = false
#   min_capacity  = 1
#   max_capacity  = 2
#   target_cpu    = 70
#   target_memory = 80
# }

# 生产环境
environment = "prod"
desired_count = 3
cpu = "1024"
memory = "2048"
auto_scaling = {
  enabled       = true
  min_capacity  = 3
  max_capacity  = 20
  target_cpu    = 60
  target_memory = 70
}

log_retention_days = 90
enable_monitoring  = true
