# 运维操作指南

## 1. 日常运维

### 1.1 服务状态监控

#### 1.1.1 查看服务状态
```bash
# 查看 ECS 集群状态
aws ecs describe-clusters \
  --clusters movie-sentiment-cluster-production \
  --region us-east-1

# 查看服务状态
aws ecs describe-services \
  --cluster movie-sentiment-cluster-production \
  --services movie-sentiment-api-service-production \
  --region us-east-1

# 查看运行中的任务
aws ecs list-tasks \
  --cluster movie-sentiment-cluster-production \
  --service-name movie-sentiment-api-service-production \
  --region us-east-1
```

#### 1.1.2 查看实例详情
```bash
# 获取任务详细信息
TASK_ARN=$(aws ecs list-tasks \
  --cluster movie-sentiment-cluster-production \
  --service-name movie-sentiment-api-service-production \
  --query 'taskArns[0]' \
  --output text \
  --region us-east-1)

aws ecs describe-tasks \
  --cluster movie-sentiment-cluster-production \
  --tasks $TASK_ARN \
  --region us-east-1
```

### 1.2 日志管理

#### 1.2.1 查看实时日志
```bash
# 实时查看日志流
aws logs tail /ecs/movie-sentiment-api-production \
  --follow \
  --region us-east-1

# 查看最近 100 条日志
aws logs tail /ecs/movie-sentiment-api-production \
  --lines 100 \
  --region us-east-1
```

#### 1.2.2 按时间筛选日志
```bash
# 使用 CloudWatch Logs Insights 查询
aws logs start-query \
  --log-group-name /ecs/movie-sentiment-api-production \
  --start-time $(date -d '1 hour ago' +%s) \
  --end-time $(date +%s) \
  --query-string 'fields @timestamp, @message | sort @timestamp desc | limit 50' \
  --region us-east-1

# 获取查询结果 (替换 QUERY_ID)
aws logs get-query-results \
  --query-id "QUERY_ID" \
  --region us-east-1
```

#### 1.2.3 常见日志查询示例
```sql
-- 查询错误日志
fields @timestamp, @message 
| filter @message like /ERROR/ 
| sort @timestamp desc 
| limit 20

-- 查询 5xx 错误
fields @timestamp, status, request_time, user_agent
| filter status >= 500
| sort @timestamp desc
| limit 20

-- 统计请求耗时分布
stats avg(request_time) as avg_latency, 
      p50(request_time) as p50,
      p90(request_time) as p90,
      p99(request_time) as p99
| bin(5m)
| sort @timestamp desc
```

### 1.3 扩缩容操作

#### 1.3.1 手动调整实例数
```bash
# 扩容到 5 个实例
aws ecs update-service \
  --cluster movie-sentiment-cluster-production \
  --service movie-sentiment-api-service-production \
  --desired-count 5 \
  --region us-east-1

# 缩容到 2 个实例
aws ecs update-service \
  --cluster movie-sentiment-cluster-production \
  --service movie-sentiment-api-service-production \
  --desired-count 2 \
  --region us-east-1
```

#### 1.3.2 配置自动扩缩容 (Application Auto Scaling)
```bash
# 注册可扩展目标
aws application-autoscaling register-scalable-target \
  --service-namespace ecs \
  --resource-id service/movie-sentiment-cluster-production/movie-sentiment-api-service-production \
  --scalable-dimension ecs:service:DesiredCount \
  --min-capacity 2 \
  --max-capacity 10 \
  --region us-east-1

# 配置 CPU 使用率扩缩容策略
aws application-autoscaling put-scaling-policy \
  --service-namespace ecs \
  --resource-id service/movie-sentiment-cluster-production/movie-sentiment-api-service-production \
  --scalable-dimension ecs:service:DesiredCount \
  --policy-name cpu-scaling \
  --policy-type TargetTrackingScaling \
  --target-tracking-scaling-policy-configuration '{
    "TargetValue": 70.0,
    "PredefinedMetricSpecification": {
      "PredefinedMetricType": "ECSServiceAverageCPUUtilization"
    },
    "ScaleOutCooldown": 60,
    "ScaleInCooldown": 300
  }' \
  --region us-east-1
```

### 1.4 部署更新

#### 1.4.1 滚动更新
```bash
# 强制新部署 (滚动更新)
aws ecs update-service \
  --cluster movie-sentiment-cluster-production \
  --service movie-sentiment-api-service-production \
  --force-new-deployment \
  --region us-east-1

# 监视部署进度
aws ecs describe-services \
  --cluster movie-sentiment-cluster-production \
  --services movie-sentiment-api-service-production \
  --query 'services[0].deployments' \
  --region us-east-1
```

#### 1.4.2 蓝绿部署 (使用 CodeDeploy)
```bash
# 创建 CodeDeploy 应用
aws deploy create-application \
  --application-name movie-sentiment-api \
  --compute-platform ECS \
  --region us-east-1

# 创建部署组
aws deploy create-deployment-group \
  --application-name movie-sentiment-api \
  --deployment-group-name production \
  --service-role-arn arn:aws:iam::123456789012:role/CodeDeployServiceRole \
  --ecs-services clusterName=movie-sentiment-cluster-production,serviceName=movie-sentiment-api-service-production \
  --load-balancer-info targetGroupPairInfoList=[{targetGroups=[{name=movie-sentiment-api-tg-production},{name=movie-sentiment-api-tg-production-green}],prodTrafficRoute={listenerArns=[arn:aws:elasticloadbalancing:us-east-1:123456789012:listener/app/...]}}] \
  --region us-east-1
```

## 2. 性能监控

### 2.1 CloudWatch 指标监控

#### 2.1.1 查看 ECS 指标
```bash
# CPU 使用率
aws cloudwatch get-metric-statistics \
  --namespace AWS/ECS \
  --metric-name CPUUtilization \
  --dimensions Name=ClusterName,Value=movie-sentiment-cluster-production Name=ServiceName,Value=movie-sentiment-api-service-production \
  --start-time $(date -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date +%Y-%m-%dT%H:%M:%S) \
  --period 300 \
  --statistics Average Maximum \
  --region us-east-1

# 内存使用率
aws cloudwatch get-metric-statistics \
  --namespace AWS/ECS \
  --metric-name MemoryUtilization \
  --dimensions Name=ClusterName,Value=movie-sentiment-cluster-production Name=ServiceName,Value=movie-sentiment-api-service-production \
  --start-time $(date -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date +%Y-%m-%dT%H:%M:%S) \
  --period 300 \
  --statistics Average Maximum \
  --region us-east-1
```

#### 2.1.2 ALB 指标
```bash
# 请求计数
aws cloudwatch get-metric-statistics \
  --namespace AWS/ApplicationELB \
  --metric-name RequestCount \
  --dimensions Name=LoadBalancer,Value=app/movie-sentiment-alb-production/abc123 \
  --start-time $(date -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date +%Y-%m-%dT%H:%M:%S) \
  --period 300 \
  --statistics Sum \
  --region us-east-1

# HTTP 错误率
aws cloudwatch get-metric-statistics \
  --namespace AWS/ApplicationELB \
  --metric-name HTTPCode_Target_5XX_Count \
  --dimensions Name=LoadBalancer,Value=app/movie-sentiment-alb-production/abc123 \
  --start-time $(date -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date +%Y-%m-%dT%H:%M:%S) \
  --period 300 \
  --statistics Sum \
  --region us-east-1
```

### 2.2 设置告警

#### 2.2.1 CPU 高使用率告警
```bash
aws cloudwatch put-metric-alarm \
  --alarm-name HighCPUUtilization \
  --alarm-description "CPU 使用率超过 70% 持续 5 分钟" \
  --metric-name CPUUtilization \
  --namespace AWS/ECS \
  --statistic Average \
  --dimensions Name=ClusterName,Value=movie-sentiment-cluster-production Name=ServiceName,Value=movie-sentiment-api-service-production \
  --period 300 \
  --threshold 70 \
  --comparison-operator GreaterThanThreshold \
  --evaluation-periods 1 \
  --alarm-actions arn:aws:sns:us-east-1:123456789012:AlertTopic \
  --ok-actions arn:aws:sns:us-east-1:123456789012:AlertTopic \
  --region us-east-1
```

#### 2.2.2 5xx 错误率告警
```bash
aws cloudwatch put-metric-alarm \
  --alarm-name High5xxErrorRate \
  --alarm-description "5xx 错误率超过 1% 持续 1 分钟" \
  --metric-name HTTPCode_Target_5XX_Count \
  --namespace AWS/ApplicationELB \
  --statistic Sum \
  --dimensions Name=LoadBalancer,Value=app/movie-sentiment-alb-production/abc123 \
  --period 60 \
  --threshold 10 \
  --comparison-operator GreaterThanThreshold \
  --evaluation-periods 1 \
  --treat-missing-data notBreaching \
  --alarm-actions arn:aws:sns:us-east-1:123456789012:AlertTopic \
  --region us-east-1
```

## 3. 备份与恢复

### 3.1 模型备份

#### 3.1.1 备份到 S3
```bash
# 备份当前模型
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
aws s3 cp models/baseline_model.joblib \
  s3://movie-sentiment-models-production/backup/baseline_model_${TIMESTAMP}.joblib
aws s3 cp models/tfidf_vectorizer.joblib \
  s3://movie-sentiment-models-production/backup/tfidf_vectorizer_${TIMESTAMP}.joblib

# 列出备份
aws s3 ls s3://movie-sentiment-models-production/backup/
```

#### 3.1.2 启用 S3 版本控制
```bash
aws s3api put-bucket-versioning \
  --bucket movie-sentiment-models-production \
  --versioning-configuration Status=Enabled \
  --region us-east-1
```

### 3.2 数据备份

#### 3.2.1 数据集备份
```bash
# 备份训练数据
aws s3 cp data/IMDB\ Dataset.csv \
  s3://movie-sentiment-models-production/data/IMDB_Dataset_$(date +%Y%m%d).csv
```

### 3.3 恢复操作

#### 3.3.1 恢复模型
```bash
# 列出可用的备份版本
aws s3 ls s3://movie-sentiment-models-production/backup/

# 恢复指定版本
VERSION="20240101_120000"
aws s3 cp s3://movie-sentiment-models-production/backup/baseline_model_${VERSION}.joblib models/
aws s3 cp s3://movie-sentiment-models-production/backup/tfidf_vectorizer_${VERSION}.joblib models/

# 重新部署服务以加载新模型
aws ecs update-service \
  --cluster movie-sentiment-cluster-production \
  --service movie-sentiment-api-service-production \
  --force-new-deployment \
  --region us-east-1
```

## 4. 安全管理

### 4.1 IAM 权限审计

#### 4.1.1 列出所有 IAM 角色
```bash
aws iam list-roles --path-prefix "/movie-sentiment/"
```

#### 4.1.2 审查角色策略
```bash
# 查看角色附加的策略
aws iam list-attached-role-policies \
  --role-name movie-sentiment-ecs-task-execution-role-production

# 查看策略详情
aws iam get-policy-version \
  --policy-arn arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy \
  --version-id v1
```

### 4.2 网络安全

#### 4.2.1 审查安全组规则
```bash
# 查看 ALB 安全组
aws ec2 describe-security-groups \
  --group-ids sg-0123456789abcdef0 \
  --region us-east-1

# 查看 ECS 服务安全组
aws ec2 describe-security-groups \
  --group-ids sg-0123456789abcdef1 \
  --region us-east-1
```

#### 4.2.2 更新安全组规则
```bash
# 添加 IP 白名单
aws ec2 authorize-security-group-ingress \
  --group-id sg-0123456789abcdef0 \
  --protocol tcp \
  --port 80 \
  --cidr 192.168.1.0/24 \
  --region us-east-1
```

### 4.3 密钥轮换

#### 4.3.1 AWS 访问密钥轮换
```bash
# 创建新密钥
aws iam create-access-key --user-name ci-cd-user

# 更新 GitHub Secrets 或 ~/.aws/credentials

# 停用旧密钥
aws iam update-access-key \
  --user-name ci-cd-user \
  --access-key-id OLD_ACCESS_KEY_ID \
  --status Inactive

# 删除旧密钥 (确认不再使用后)
aws iam delete-access-key \
  --user-name ci-cd-user \
  --access-key-id OLD_ACCESS_KEY_ID
```

#### 4.3.2 Secrets Manager 密钥轮换
```bash
# 启用自动轮换
aws secretsmanager rotate-secret \
  --secret-id /movie-sentiment/production/db-password \
  --rotation-lambda-arn arn:aws:lambda:us-east-1:123456789012:function:SecretsManagerRotation \
  --rotation-rules AutomaticallyAfterDays=30 \
  --region us-east-1
```

## 5. 成本管理

### 5.1 成本监控

#### 5.1.1 查看当前账单
```bash
aws ce get-cost-and-usage \
  --time-period Start=$(date -d "first day of this month" +%Y-%m-%d),End=$(date +%Y-%m-%d) \
  --granularity MONTHLY \
  --metrics "BlendedCost" "UnblendedCost" "UsageQuantity" \
  --group-by Type=DIMENSION,Key=SERVICE \
  --region us-east-1
```

#### 5.1.2 成本预测
```bash
aws ce get-cost-forecast \
  --time-period Start=$(date +%Y-%m-%d),End=$(date -d "last day of this month" +%Y-%m-%d) \
  --metric BLENDED_COST \
  --granularity MONTHLY \
  --region us-east-1
```

### 5.2 成本优化

#### 5.2.1 Fargate 计算资源优化
```bash
# 根据实际负载调整任务大小
# 修改 terraform/variables.tf
variable "instance_size" {
  default = {
    cpu    = "256"  # 0.25 vCPU
    memory = "512"  # 512 MB
  }
}

# 应用更改
terraform apply -var "environment=production"
```

#### 5.2.2 配置 Savings Plans
```bash
# 购买 Compute Savings Plans
aws savingsplans create_savings_plan \
  --savings_plan-type COMPUTE_SP \
  --commitment "0.01" \
  --term "ONE_YEAR" \
  --payment-option NO_UPFRONT \
  --region us-east-1
```

#### 5.2.3 非生产环境资源调度
```bash
# 开发环境工作时间自动停止 (使用 EventBridge + Lambda)
# 停止开发环境服务
aws ecs update-service \
  --cluster movie-sentiment-cluster-development \
  --service movie-sentiment-api-service-development \
  --desired-count 0 \
  --region us-east-1

# 工作日早晨启动
aws ecs update-service \
  --cluster movie-sentiment-cluster-development \
  --service movie-sentiment-api-service-development \
  --desired-count 2 \
  --region us-east-1
```

## 6. 版本管理

### 6.1 镜像版本管理

#### 6.1.1 查看镜像版本
```bash
# 列出 ECR 仓库中的镜像
aws ecr list-images \
  --repository-name movie-sentiment-api-production \
  --region us-east-1

# 详细信息
aws ecr describe-images \
  --repository-name movie-sentiment-api-production \
  --region us-east-1
```

#### 6.1.2 镜像清理策略
```bash
# 设置生命周期策略
aws ecr put-lifecycle-policy \
  --repository-name movie-sentiment-api-production \
  --lifecycle-policy-text '{
    "rules": [
      {
        "rulePriority": 1,
        "description": "保留最近 10 个镜像",
        "selection": {
          "tagStatus": "any",
          "countType": "imageCountMoreThan",
          "countNumber": 10
        },
        "action": {
          "type": "expire"
        }
      },
      {
        "rulePriority": 2,
        "description": "删除 30 天前的镜像",
        "selection": {
          "tagStatus": "untagged",
          "countType": "sinceImagePushed",
          "countUnit": "days",
          "countNumber": 30
        },
        "action": {
          "type": "expire"
        }
      }
    ]
  }' \
  --region us-east-1
```

### 6.2 基础设施版本管理

#### 6.2.1 Terraform 状态管理
```bash
# 锁定 Terraform 版本 (在 terraform/main.tf 中配置)
terraform {
  required_version = ">= 1.5.0, < 1.7.0"
}

# 查看 Terraform 状态
terraform state list

# 导出状态
terraform state pull > terraform_state_backup.json
```

#### 6.2.2 Terraform 模块版本
```bash
# 使用固定版本的模块 (在 terraform/main.tf 中配置)
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"
  # ...
}
```

## 7. 例行维护

### 7.1 每日检查清单
- [ ] 服务状态检查 (所有任务运行正常)
- [ ] 错误日志检查 (无新增错误)
- [ ] 性能指标检查 (CPU/内存正常)
- [ ] 告警通知确认 (无未处理告警)

### 7.2 每周检查清单
- [ ] 成本使用分析
- [ ] 安全组规则审计
- [ ] IAM 权限审查
- [ ] 备份完整性验证

### 7.3 每月检查清单
- [ ] 依赖包安全更新
- [ ] 基础镜像安全更新
- [ ] TLS 证书有效期检查
- [ ] 成本优化机会分析
- [ ] 灾难恢复演练
