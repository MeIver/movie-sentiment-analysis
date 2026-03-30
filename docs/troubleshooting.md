# 故障排查手册

## 1. 故障排查流程

### 1.1 通用排查流程
```
1. 确认问题现象
   ↓
2. 收集相关信息 (日志、指标、事件)
   ↓
3. 定位问题范围 (网络、应用、基础设施)
   ↓
4. 分析根本原因
   ↓
5. 实施修复措施
   ↓
6. 验证修复结果
   ↓
7. 记录故障案例
```

### 1.2 紧急联系清单
| 角色 | 联系方式 | 职责 |
|------|----------|------|
| 运维值班 | oncall@example.com | 基础设施问题 |
| 开发团队 | dev@example.com | 应用问题 |
| 安全团队 | security@example.com | 安全问题 |
| AWS支持 | AWS控制台 | 云服务问题 |

## 2. 常见故障及解决方案

### 2.1 服务无法访问

#### 症状
- API返回502/503错误
- 健康检查失败
- 负载均衡器显示目标不健康

#### 排查步骤

**步骤1: 检查ECS服务状态**
```bash
aws ecs describe-services \
    --cluster sentiment-analysis-prod-cluster \
    --services sentiment-analysis-prod-service \
    --query 'services[0].{Status:status, Running:runningCount, Desired:desiredCount, Pending:pendingCount, Events:events[:3]}'
```

**步骤2: 检查任务状态**
```bash
# 列出所有任务
aws ecs list-tasks \
    --cluster sentiment-analysis-prod-cluster \
    --service-name sentiment-analysis-prod-service

# 查看任务详情
aws ecs describe-tasks \
    --cluster sentiment-analysis-prod-cluster \
    --tasks <task-id> \
    --query 'tasks[0].{Status:lastStatus, HealthStatus:healthStatus, StoppedReason:stoppedReason, Containers:containers[0].{Name:name, ExitCode:exitCode, Reason:reason}}'
```

**步骤3: 检查目标组健康**
```bash
aws elbv2 describe-target-health \
    --target-group-arn <target-group-arn> \
    --query 'TargetHealthDescriptions[*].{Target:Target.Id, State:TargetHealth.State, Reason:TargetHealth.Reason}'
```

**常见原因及解决方案**

| 原因 | 症状 | 解决方案 |
|------|------|----------|
| 任务启动失败 | ExitCode非0 | 查看应用日志，修复代码或配置 |
| 健康检查失败 | HealthStatus为UNHEALTHY | 检查/health端点，调整健康检查配置 |
| 资源不足 | 无法启动任务 | 增加ECS集群容量或调整任务资源 |
| 镜像拉取失败 | ImagePullBackOff | 检查ECR权限和镜像标签 |

### 2.2 应用崩溃/重启

#### 症状
- 任务频繁重启
- Exit Code 137 (OOM)
- Exit Code 1 (应用错误)

#### 排查步骤

**步骤1: 查看容器退出原因**
```bash
aws ecs describe-tasks \
    --cluster sentiment-analysis-prod-cluster \
    --tasks <task-id> \
    --query 'tasks[0].containers[0].{ExitCode:exitCode, Reason:reason, LastStatus:lastStatus}'
```

**步骤2: 查看应用日志**
```bash
# 查看最后100行日志
aws logs get-log-events \
    --log-group-name /ecs/sentiment-analysis-prod \
    --log-stream-name <container-name>/<task-id> \
    --limit 100 \
    --start-from-head false

# 搜索错误日志
aws logs filter-log-events \
    --log-group-name /ecs/sentiment-analysis-prod \
    --filter-pattern "ERROR OR CRITICAL OR Exception" \
    --start-time $(date -d '1 hour ago' +%s)000
```

**步骤3: 检查内存使用情况**
```bash
aws cloudwatch get-metric-statistics \
    --namespace AWS/ECS \
    --metric-name MemoryUtilization \
    --dimensions Name=ClusterName,Value=sentiment-analysis-prod-cluster Name=ServiceName,Value=sentiment-analysis-prod-service \
    --statistics Maximum \
    --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ) \
    --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
    --period 60
```

**常见原因及解决方案**

| Exit Code | 原因 | 解决方案 |
|-----------|------|----------|
| 0 | 正常退出 | 检查应用逻辑 |
| 1 | 应用错误 | 查看日志修复代码 |
| 137 | OOM Killed | 增加任务内存限制 |
| 139 | 段错误 | 检查依赖库兼容性 |
| 143 | 被SIGTERM终止 | 检查优雅关闭逻辑 |

### 2.3 性能问题

#### 症状
- 响应时间慢 (>2秒)
- CPU使用率高 (>80%)
- 内存使用率高 (>80%)

#### 排查步骤

**步骤1: 查看性能指标**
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

# 响应时间
aws cloudwatch get-metric-statistics \
    --namespace AWS/ApplicationELB \
    --metric-name TargetResponseTime \
    --dimensions Name=LoadBalancer,Value=<load-balancer-name> \
    --statistics Average \
    --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ) \
    --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
    --period 300
```

**步骤2: 分析应用日志**
```bash
# 查找慢请求
aws logs filter-log-events \
    --log-group-name /ecs/sentiment-analysis-prod \
    --filter-pattern '{ $.processing_time_ms > 1000 }' \
    --start-time $(date -d '1 hour ago' +%s)000
```

**步骤3: 压力测试**
```bash
# 使用ab进行压力测试
ab -n 1000 -c 50 -H "Content-Type: application/json" \
   -p post-data.json \
   https://api.example.com/predict

# 使用curl测试单个请求
curl -w "@curl-format.txt" -o /dev/null -s \
     https://api.example.com/health
```

**常见原因及解决方案**

| 问题 | 原因 | 解决方案 |
|------|------|----------|
| CPU高 | 计算密集型请求 | 优化算法，增加CPU资源 |
| 内存高 | 内存泄漏 | 检查代码，增加内存限制 |
| 响应慢 | 模型加载慢 | 预加载模型，使用缓存 |
| 响应慢 | 并发不足 | 增加任务数量 |

### 2.4 模型加载失败

#### 症状
- /model/info返回loaded: false
- 预测API返回503错误
- 日志显示模型文件不存在

#### 排查步骤

**步骤1: 检查模型文件**
```bash
# 检查S3中的模型文件
aws s3 ls s3://sentiment-model-artifacts/models/latest/

# 检查任务定义中的模型路径
aws ecs describe-task-definition \
    --task-definition sentiment-analysis-prod \
    --query 'taskDefinition.containerDefinitions[0].environment'
```

**步骤2: 检查IAM权限**
```bash
# 检查任务角色权限
aws iam get-role --role-name sentiment-analysis-prod-ecs-task-role
aws iam list-attached-role-policies --role-name sentiment-analysis-prod-ecs-task-role
```

**步骤3: 查看模型加载日志**
```bash
aws logs filter-log-events \
    --log-group-name /ecs/sentiment-analysis-prod \
    --filter-pattern "model" \
    --start-time $(date -d '1 hour ago' +%s)000
```

**解决方案**
```bash
# 1. 手动上传模型到S3
aws s3 cp models/baseline_model.joblib s3://sentiment-model-artifacts/models/latest/
aws s3 cp models/tfidf_vectorizer.joblib s3://sentiment-model-artifacts/models/latest/

# 2. 重新部署服务
aws ecs update-service \
    --cluster sentiment-analysis-prod-cluster \
    --service sentiment-analysis-prod-service \
    --force-new-deployment
```

### 2.5 部署失败

#### 症状
- ECS部署卡住
- 新任务持续失败
- 回滚频繁触发

#### 排查步骤

**步骤1: 查看部署事件**
```bash
aws ecs describe-services \
    --cluster sentiment-analysis-prod-cluster \
    --services sentiment-analysis-prod-service \
    --query 'services[0].events[:10]'
```

**步骤2: 检查任务启动错误**
```bash
# 查看最近停止的任务
aws ecs list-tasks \
    --cluster sentiment-analysis-prod-cluster \
    --desired-status STOPPED \
    --query 'taskArns[:5]'

# 查看停止原因
aws ecs describe-tasks \
    --cluster sentiment-analysis-prod-cluster \
    --tasks <task-arn> \
    --query 'tasks[0].{StoppedReason:stoppedReason, Containers:containers[0].{Reason:reason, ExitCode:exitCode}}'
```

**步骤3: 检查镜像**
```bash
# 验证镜像是否存在
aws ecr describe-images \
    --repository-name sentiment-analysis \
    --image-ids imageTag=<tag>

# 本地测试镜像
docker run -p 8000:8000 <account>.dkr.ecr.us-east-1.amazonaws.com/sentiment-analysis:<tag>
```

**常见原因及解决方案**

| 原因 | 解决方案 |
|------|----------|
| 镜像不存在 | 重新构建并推送镜像 |
| 任务定义错误 | 检查容器定义JSON |
| 资源不足 | 增加ECS集群容量 |
| 健康检查失败 | 调整健康检查配置或修复应用 |

### 2.6 网络问题

#### 症状
- 连接超时
- DNS解析失败
- 无法访问外部服务

#### 排查步骤

**步骤1: 检查安全组**
```bash
# 查看安全组规则
aws ec2 describe-security-groups \
    --group-ids <security-group-id> \
    --query 'SecurityGroups[0].{Ingress:IpPermissions, Egress:IpPermissionsEgress}'
```

**步骤2: 检查网络ACL**
```bash
aws ec2 describe-network-acls \
    --filters Name=vpc-id,Values=<vpc-id> \
    --query 'NetworkAcls[*].{Entries:Entries}'
```

**步骤3: 检查VPC Flow Logs**
```bash
# 查看流日志
aws logs filter-log-events \
    --log-group-name /aws/vpc/flowlogs \
    --filter-pattern "REJECT" \
    --start-time $(date -d '1 hour ago' +%s)000
```

**解决方案**
```bash
# 添加入站规则
aws ec2 authorize-security-group-ingress \
    --group-id <security-group-id> \
    --protocol tcp \
    --port 8000 \
    --source-group <alb-security-group-id>

# 添加出站规则
aws ec2 authorize-security-group-egress \
    --group-id <security-group-id> \
    --protocol tcp \
    --port 443 \
    --cidr 0.0.0.0/0
```

### 2.7 存储问题

#### 症状
- S3访问失败
- 模型下载失败
- 权限拒绝错误

#### 排查步骤

**步骤1: 检查S3存储桶策略**
```bash
aws s3api get-bucket-policy --bucket sentiment-model-artifacts
aws s3api get-bucket-policy-status --bucket sentiment-model-artifacts
```

**步骤2: 检查IAM权限**
```bash
# 检查任务角色
aws iam simulate-principal-policy \
    --policy-source-arn <task-role-arn> \
    --action-names s3:GetObject s3:ListBucket \
    --resource-arns arn:aws:s3:::sentiment-model-artifacts arn:aws:s3:::sentiment-model-artifacts/*
```

**步骤3: 测试S3访问**
```bash
# 使用任务角色测试
aws sts assume-role \
    --role-arn <task-role-arn> \
    --role-session-name test

# 使用临时凭证访问S3
aws s3 ls s3://sentiment-model-artifacts/models/
```

## 3. 日志分析技巧

### 3.1 常用日志查询

```bash
# 查询特定时间段的错误
aws logs filter-log-events \
    --log-group-name /ecs/sentiment-analysis-prod \
    --start-time $(date -d '2024-01-01 00:00:00' +%s)000 \
    --end-time $(date -d '2024-01-01 23:59:59' +%s)000 \
    --filter-pattern "ERROR"

# 查询特定请求ID
aws logs filter-log-events \
    --log-group-name /ecs/sentiment-analysis-prod \
    --filter-pattern '{ $.request_id = "abc-123" }'

# 统计错误数量
aws logs start-query \
    --log-group-name /ecs/sentiment-analysis-prod \
    --start-time $(date -d '1 day ago' +%s) \
    --end-time $(date +%s) \
    --query-string 'fields @timestamp, @message | filter @message like /ERROR/ | stats count() by bin(1h)'
```

### 3.2 CloudWatch Logs Insights 查询

```sql
-- 查找最慢的请求
fields @timestamp, @message, @request_id
| filter @message like /processing_time_ms/
| parse @message /processing_time_ms": (?<time>\d+)/
| filter time > 1000
| sort time desc
| limit 100

-- 错误率统计
fields @timestamp, @message
| filter @message like /ERROR/
| stats count(*) as error_count by bin(5m)

-- 请求路径分析
fields @timestamp, @message
| parse @message /"path": "(?<path>[^"]+)"/
| stats count(*) as request_count by path
| sort request_count desc
| limit 20
```

## 4. 监控告警排查

### 4.1 告警响应流程

```
收到告警
   ↓
确认告警严重性 (P0/P1/P2)
   ↓
查看相关指标和日志
   ↓
判断是否为真实故障
   ↓
是 → 执行应急预案
否 → 调整告警阈值
   ↓
记录处理过程
   ↓
复盘总结
```

### 4.2 常见告警处理

**High CPU Utilization**
```bash
# 1. 查看CPU趋势
aws cloudwatch get-metric-statistics \
    --namespace AWS/ECS \
    --metric-name CPUUtilization \
    --dimensions Name=ClusterName,Value=sentiment-analysis-prod-cluster Name=ServiceName,Value=sentiment-analysis-prod-service \
    --statistics Average Maximum \
    --start-time $(date -u -d '6 hours ago' +%Y-%m-%dT%H:%M:%SZ) \
    --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
    --period 300

# 2. 如果是持续高负载，扩容
aws ecs update-service \
    --cluster sentiment-analysis-prod-cluster \
    --service sentiment-analysis-prod-service \
    --desired-count 10

# 3. 如果是突发流量，检查是否需要优化
```

**High Error Rate**
```bash
# 1. 查看错误日志
aws logs filter-log-events \
    --log-group-name /ecs/sentiment-analysis-prod \
    --filter-pattern "ERROR" \
    --start-time $(date -d '1 hour ago' +%s)000

# 2. 如果是应用错误，考虑回滚
./scripts/deploy.sh rollback -e prod

# 3. 如果是依赖服务问题，联系相关团队
```

## 5. 恢复操作

### 5.1 服务恢复检查清单

- [ ] 服务状态正常 (Running == Desired)
- [ ] 健康检查通过
- [ ] 响应时间正常 (< 500ms)
- [ ] 错误率正常 (< 1%)
- [ ] 日志无异常
- [ ] 监控指标正常
- [ ] 业务功能验证通过

### 5.2 验证命令

```bash
#!/bin/bash
# verify-recovery.sh

echo "=== 服务恢复验证 ==="

# 1. 检查ECS服务
echo "1. 检查ECS服务状态..."
aws ecs describe-services \
    --cluster sentiment-analysis-prod-cluster \
    --services sentiment-analysis-prod-service \
    --query 'services[0].{Status:status, Running:runningCount, Desired:desiredCount}'

# 2. 健康检查
echo "2. 执行健康检查..."
for i in {1..5}; do
    response=$(curl -s -o /dev/null -w "%{http_code}" https://api.example.com/health)
    if [ "$response" = "200" ]; then
        echo "✓ 健康检查通过 ($i/5)"
    else
        echo "✗ 健康检查失败: HTTP $response"
        exit 1
    fi
    sleep 2
done

# 3. 功能测试
echo "3. 执行功能测试..."
curl -X POST https://api.example.com/predict \
    -H "Content-Type: application/json" \
    -d '{"text": "This is a test"}' \
    -s | jq .

# 4. 性能测试
echo "4. 执行性能测试..."
ab -n 100 -c 10 -H "Content-Type: application/json" \
   -p post-data.json \
   https://api.example.com/predict 2>&1 | grep "Requests per second"

echo "=== 验证完成 ==="
```

## 6. 故障案例库

### 案例1: 模型文件损坏导致服务启动失败
**时间**: 2024-01-15 14:30  
**症状**: 所有新启动的任务立即退出，Exit Code 1  
**原因**: S3上的模型文件损坏  
**解决**: 从备份恢复模型文件  
**预防**: 增加模型文件校验和验证

### 案例2: 内存泄漏导致OOM
**时间**: 2024-01-20 03:00  
**症状**: 任务每小时重启一次，Exit Code 137  
**原因**: 批处理请求时未释放内存  
**解决**: 修复代码，增加内存限制  
**预防**: 增加内存使用监控告警

### 案例3: 证书过期导致HTTPS失败
**时间**: 2024-02-01 00:00  
**症状**: HTTPS请求失败，证书错误  
**原因**: ACM证书自动续期失败  
**解决**: 手动续期证书  
**预防**: 设置证书过期告警（提前30天）

## 7. 工具和资源

### 7.1 故障排查工具

| 工具 | 用途 | 命令 |
|------|------|------|
| AWS CLI | 查看资源状态 | aws ecs describe-services |
| curl | 测试API | curl -v https://api.example.com |
| jq | JSON解析 | aws ... \| jq '.' |
| ab | 压力测试 | ab -n 1000 -c 10 <url> |
| netcat | 网络测试 | nc -zv <host> <port> |

### 7.2 有用的AWS文档

- [ECS故障排查](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/troubleshooting.html)
- [ALB故障排查](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-troubleshooting.html)
- [CloudWatch Logs故障排查](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/Troubleshooting.html)

### 7.3 内部资源

- 架构图: [architecture.md](./architecture.md)
- 部署文档: [deployment.md](./deployment.md)
- 运维指南: [operations.md](./operations.md)
