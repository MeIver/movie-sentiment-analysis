# 运维操作指南

## 1. 日常运维任务

### 1.1 服务状态检查

#### 检查ECS服务状态
```bash
# 查看服务状态
aws ecs describe-services \
    --cluster sentiment-analysis-prod-cluster \
    --services sentiment-analysis-prod-service \
    --query 'services[0].{Name:serviceName, Status:status, Running:runningCount, Desired:desiredCount, Pending:pendingCount}'

# 查看运行中的任务
aws ecs list-tasks \
    --cluster sentiment-analysis-prod-cluster \
    --service-name sentiment-analysis-prod-service \
    --desired-status RUNNING

# 查看任务详情
aws ecs describe-tasks \
    --cluster sentiment-analysis-prod-cluster \
    --tasks <task-id>
```

#### 检查负载均衡器
```bash
# 查看目标组健康状态
aws elbv2 describe-target-health \
    --target-group-arn <target-group-arn>

# 查看ALB指标
aws cloudwatch get-metric-statistics \
    --namespace AWS/ApplicationELB \
    --metric-name RequestCount \
    --dimensions Name=LoadBalancer,Value=<load-balancer-name> \
    --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ) \
    --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
    --period 300 \
    --statistics Sum
```

### 1.2 日志查看

#### 实时日志
```bash
# 查看应用日志
aws logs tail /ecs/sentiment-analysis-prod --follow

# 查看特定时间段的日志
aws logs filter-log-events \
    --log-group-name /ecs/sentiment-analysis-prod \
    --start-time $(date -d '1 hour ago' +%s)000 \
    --filter-pattern "ERROR"
```

#### 日志查询
```bash
# 查询错误日志
aws logs start-query \
    --log-group-name /ecs/sentiment-analysis-prod \
    --start-time $(date -d '1 hour ago' +%s) \
    --end-time $(date +%s) \
    --query-string 'fields @timestamp, @message | filter @message like /ERROR/ | sort @timestamp desc | limit 100'

# 获取查询结果
aws logs get-query-results --query-id <query-id>
```

### 1.3 性能监控

#### 查看CloudWatch仪表板
```bash
# 打开CloudWatch控制台
open https://console.aws.amazon.com/cloudwatch/dashboards

# 或使用AWS CLI获取指标数据
aws cloudwatch get-metric-data \
    --metric-data-queries file://metric-queries.json \
    --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ) \
    --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ)
```

#### 关键指标监控
```bash
# CPU利用率
aws cloudwatch get-metric-statistics \
    --namespace AWS/ECS \
    --metric-name CPUUtilization \
    --dimensions Name=ClusterName,Value=sentiment-analysis-prod-cluster Name=ServiceName,Value=sentiment-analysis-prod-service \
    --statistics Average \
    --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ) \
    --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
    --period 300

# 内存利用率
aws cloudwatch get-metric-statistics \
    --namespace AWS/ECS \
    --metric-name MemoryUtilization \
    --dimensions Name=ClusterName,Value=sentiment-analysis-prod-cluster Name=ServiceName,Value=sentiment-analysis-prod-service \
    --statistics Average \
    --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ) \
    --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
    --period 300
```

## 2. 扩缩容操作

### 2.1 手动扩缩容

#### 调整ECS服务任务数
```bash
# 扩容到10个任务
aws ecs update-service \
    --cluster sentiment-analysis-prod-cluster \
    --service sentiment-analysis-prod-service \
    --desired-count 10

# 缩容到2个任务
aws ecs update-service \
    --cluster sentiment-analysis-prod-cluster \
    --service sentiment-analysis-prod-service \
    --desired-count 2
```

#### 使用Terraform调整
```bash
cd infrastructure/terraform

# 修改terraform.tfvars
cat >> terraform.tfvars << EOF
desired_count = 10
EOF

# 应用变更
terraform apply
```

### 2.2 自动扩缩容配置

#### 查看自动扩缩容策略
```bash
# 查看扩缩容目标
aws application-autoscaling describe-scalable-targets \
    --service-namespace ecs

# 查看扩缩容策略
aws application-autoscaling describe-scaling-policies \
    --service-namespace ecs
```

#### 修改自动扩缩容配置
```bash
# 更新扩缩容目标
aws application-autoscaling register-scalable-target \
    --service-namespace ecs \
    --resource-id service/sentiment-analysis-prod-cluster/sentiment-analysis-prod-service \
    --scalable-dimension ecs:service:DesiredCount \
    --min-capacity 2 \
    --max-capacity 20
```

## 3. 配置更新

### 3.1 更新环境变量

#### 更新ECS任务定义
```bash
# 获取当前任务定义
aws ecs describe-task-definition \
    --task-definition sentiment-analysis-prod \
    --query 'taskDefinition'

# 创建新的任务定义版本
aws ecs register-task-definition \
    --family sentiment-analysis-prod \
    --container-definitions file://new-container-def.json

# 更新服务使用新任务定义
aws ecs update-service \
    --cluster sentiment-analysis-prod-cluster \
    --service sentiment-analysis-prod-service \
    --task-definition sentiment-analysis-prod
```

### 3.2 更新密钥

#### 更新AWS Secrets Manager
```bash
# 更新密钥值
aws secretsmanager put-secret-value \
    --secret-id sentiment-analysis/prod/api-key \
    --secret-string '{"api_key":"new-secret-value"}'

# 强制重新部署以使用新密钥
aws ecs update-service \
    --cluster sentiment-analysis-prod-cluster \
    --service sentiment-analysis-prod-service \
    --force-new-deployment
```

## 4. 备份与恢复

### 4.1 模型备份

#### 手动备份
```bash
# 使用备份脚本
./scripts/backup.sh create

# 或手动备份到S3
aws s3 sync models/ s3://sentiment-model-backups/models/$(date +%Y%m%d_%H%M%S)/
```

#### 自动备份
```bash
# 创建定时任务 (cron)
cat > /etc/cron.d/sentiment-backup << EOF
0 2 * * * root /app/scripts/backup.sh create >> /var/log/sentiment-backup.log 2>&1
EOF
```

### 4.2 模型恢复

#### 从备份恢复
```bash
# 使用备份脚本
./scripts/backup.sh restore s3://sentiment-model-backups/models/20240101_120000.tar.gz

# 或手动恢复
aws s3 sync s3://sentiment-model-backups/models/20240101_120000/ models/

# 重新部署服务
aws ecs update-service \
    --cluster sentiment-analysis-prod-cluster \
    --service sentiment-analysis-prod-service \
    --force-new-deployment
```

### 4.3 Terraform状态备份

```bash
# 备份Terraform状态
aws s3 cp s3://sentiment-terraform-state/infrastructure/terraform.tfstate \
    s3://sentiment-terraform-state-backup/terraform-$(date +%Y%m%d_%H%M%S).tfstate
```

## 5. 安全操作

### 5.1 安全组管理

#### 查看安全组规则
```bash
# 列出安全组
aws ec2 describe-security-groups \
    --filters Name=tag:Project,Values=sentiment-analysis \
    --query 'SecurityGroups[*].{Name:GroupName, ID:GroupId}'

# 查看特定安全组规则
aws ec2 describe-security-groups \
    --group-ids <security-group-id>
```

#### 更新安全组规则
```bash
# 添加入站规则
aws ec2 authorize-security-group-ingress \
    --group-id <security-group-id> \
    --protocol tcp \
    --port 8000 \
    --source-group <source-security-group-id>

# 删除入站规则
aws ec2 revoke-security-group-ingress \
    --group-id <security-group-id> \
    --protocol tcp \
    --port 8000 \
    --cidr 0.0.0.0/0
```

### 5.2 IAM权限审计

```bash
# 查看角色策略
aws iam get-role --role-name sentiment-analysis-prod-ecs-task-role
aws iam list-attached-role-policies --role-name sentiment-analysis-prod-ecs-task-role

# 查看策略内容
aws iam get-policy-version \
    --policy-arn <policy-arn> \
    --version-id v1
```

### 5.3 WAF规则管理

```bash
# 查看WAF规则
aws wafv2 list-web-acls --scope REGIONAL

# 获取WAF指标
aws cloudwatch get-metric-statistics \
    --namespace AWS/WAFV2 \
    --metric-name AllowedRequests \
    --dimensions Name=WebACL,Value=sentiment-analysis-prod-waf \
    --statistics Sum \
    --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ) \
    --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
    --period 300
```

## 6. 告警管理

### 6.1 查看告警

```bash
# 列出所有告警
aws cloudwatch describe-alarms \
    --alarm-name-prefix sentiment-analysis-prod

# 查看告警历史
aws cloudwatch describe-alarm-history \
    --alarm-name sentiment-analysis-prod-high-cpu
```

### 6.2 临时禁用告警

```bash
# 禁用告警
aws cloudwatch disable-alarm-actions \
    --alarm-names sentiment-analysis-prod-high-cpu

# 启用告警
aws cloudwatch enable-alarm-actions \
    --alarm-names sentiment-analysis-prod-high-cpu
```

### 6.3 创建临时告警

```bash
# 创建临时高优先级告警
aws cloudwatch put-metric-alarm \
    --alarm-name sentiment-analysis-prod-temp-alert \
    --alarm-description "临时告警" \
    --metric-name CPUUtilization \
    --namespace AWS/ECS \
    --statistic Average \
    --period 300 \
    --threshold 90 \
    --comparison-operator GreaterThanThreshold \
    --dimensions Name=ClusterName,Value=sentiment-analysis-prod-cluster Name=ServiceName,Value=sentiment-analysis-prod-service \
    --evaluation-periods 2 \
    --alarm-actions <sns-topic-arn>
```

## 7. 成本优化

### 7.1 查看成本

```bash
# 使用AWS Cost Explorer
open https://console.aws.amazon.com/cost-management/home

# 或使用AWS CLI
aws ce get-cost-and-usage \
    --time-period Start=$(date -d '7 days ago' +%Y-%m-%d),End=$(date +%Y-%m-%d) \
    --granularity DAILY \
    --metrics BlendedCost \
    --group-by Type=DIMENSION,Key=SERVICE
```

### 7.2 优化建议

#### 调整Fargate任务大小
```bash
# 查看当前资源使用情况
aws cloudwatch get-metric-statistics \
    --namespace AWS/ECS \
    --metric-name CPUUtilization \
    --dimensions Name=ClusterName,Value=sentiment-analysis-prod-cluster Name=ServiceName,Value=sentiment-analysis-prod-service \
    --statistics Maximum \
    --start-time $(date -u -d '7 days ago' +%Y-%m-%dT%H:%M:%SZ) \
    --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
    --period 86400

# 如果CPU持续低于30%，考虑减小任务规格
```

#### 使用Spot实例
```bash
# 修改任务定义使用Fargate Spot
aws ecs update-service \
    --cluster sentiment-analysis-prod-cluster \
    --service sentiment-analysis-prod-service \
    --capacity-provider-strategy capacityProvider=FARGATE_SPOT,weight=1,base=1
```

## 8. 定期维护任务

### 8.1 每日检查清单

```bash
#!/bin/bash
# daily-check.sh

echo "=== 每日检查 $(date) ==="

# 1. 服务状态
echo "1. 检查服务状态..."
aws ecs describe-services \
    --cluster sentiment-analysis-prod-cluster \
    --services sentiment-analysis-prod-service \
    --query 'services[0].{Status:status, Running:runningCount, Desired:desiredCount}'

# 2. 健康检查
echo "2. 健康检查..."
curl -s https://api.example.com/health | jq .

# 3. 错误日志检查
echo "3. 检查24小时内错误..."
aws logs filter-log-events \
    --log-group-name /ecs/sentiment-analysis-prod \
    --start-time $(date -d '24 hours ago' +%s)000 \
    --filter-pattern "ERROR" \
    --query 'length(events)'

# 4. 证书过期检查
echo "4. 检查SSL证书过期时间..."
openssl s_client -connect api.example.com:443 -servername api.example.com 2>/dev/null | openssl x509 -noout -dates

echo "=== 检查完成 ==="
```

### 8.2 每周维护

```bash
#!/bin/bash
# weekly-maintenance.sh

echo "=== 每周维护 $(date) ==="

# 1. 清理旧日志
aws logs delete-log-stream \
    --log-group-name /ecs/sentiment-analysis-prod \
    --log-stream-name <old-stream-name>

# 2. 清理旧镜像
aws ecr batch-delete-image \
    --repository-name sentiment-analysis \
    --image-ids $(aws ecr describe-images \
        --repository-name sentiment-analysis \
        --query 'imageDetails[?imagePushedAt<`'$(date -d '30 days ago' +%Y-%m-%d)'`].imageTag' \
        --output text | head -10)

# 3. 备份检查
./scripts/backup.sh list

# 4. 成本审查
aws ce get-cost-and-usage \
    --time-period Start=$(date -d '7 days ago' +%Y-%m-%d),End=$(date +%Y-%m-%d) \
    --granularity DAILY \
    --metrics BlendedCost

echo "=== 维护完成 ==="
```

### 8.3 每月维护

- 审查IAM权限
- 更新基础镜像
- 安全补丁更新
- 性能基准测试
- 灾难恢复演练

## 9. 应急操作

### 9.1 服务完全不可用

```bash
# 1. 检查ECS服务状态
aws ecs describe-services \
    --cluster sentiment-analysis-prod-cluster \
    --services sentiment-analysis-prod-service

# 2. 检查ALB目标组健康
aws elbv2 describe-target-health \
    --target-group-arn <target-group-arn>

# 3. 如果任务持续崩溃，查看日志
aws logs tail /ecs/sentiment-analysis-prod --follow

# 4. 紧急回滚到上一个版本
./scripts/deploy.sh rollback -e prod
```

### 9.2 高CPU/内存使用

```bash
# 1. 立即扩容
aws ecs update-service \
    --cluster sentiment-analysis-prod-cluster \
    --service sentiment-analysis-prod-service \
    --desired-count 10

# 2. 重启任务
aws ecs update-service \
    --cluster sentiment-analysis-prod-cluster \
    --service sentiment-analysis-prod-service \
    --force-new-deployment
```

### 9.3 安全事件响应

```bash
# 1. 立即隔离 (修改安全组)
aws ec2 revoke-security-group-ingress \
    --group-id <security-group-id> \
    --protocol tcp \
    --port 8000 \
    --cidr 0.0.0.0/0

# 2. 保留日志
aws logs create-export-task \
    --task-name security-incident-$(date +%Y%m%d) \
    --log-group-name /ecs/sentiment-analysis-prod \
    --from $(date -d '24 hours ago' +%s)000 \
    --to $(date +%s)000 \
    --destination security-logs-bucket

# 3. 启动调查实例进行取证
```

## 10. 运维工具

### 10.1 常用脚本

| 脚本 | 用途 | 示例 |
|------|------|------|
| deploy.sh | 部署管理 | ./scripts/deploy.sh status -e prod |
| health-check.sh | 健康检查 | ./scripts/health-check.sh https://api.example.com |
| backup.sh | 备份管理 | ./scripts/backup.sh create |
| setup-local.sh | 本地开发 | ./scripts/setup-local.sh |

### 10.2 常用别名

```bash
# 添加到 ~/.bashrc
alias ecs-status='aws ecs describe-services --cluster sentiment-analysis-prod-cluster --services sentiment-analysis-prod-service'
alias ecs-logs='aws logs tail /ecs/sentiment-analysis-prod --follow'
alias ecs-restart='aws ecs update-service --cluster sentiment-analysis-prod-cluster --service sentiment-analysis-prod-service --force-new-deployment'
alias tf-plan='cd infrastructure/terraform && terraform plan'
alias tf-apply='cd infrastructure/terraform && terraform apply'
```
