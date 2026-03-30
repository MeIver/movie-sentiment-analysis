# 故障排查手册

## 1. 故障排查概述

### 1.1 排查流程

```
┌─────────────────────────────────────────────────────────────────┐
│                        故障排查流程                                │
│                                                                 │
│   ┌──────────────┐     ┌──────────────┐     ┌──────────────┐    │
│   │  问题发现    │────▶│  信息收集    │────▶│  问题定位    │    │
│   │  (告警/反馈) │     │  (日志/指标) │     │  (根因分析)  │    │
│   └──────────────┘     └──────────────┘     └──────────────┘    │
│                                 │                               │
│                                 ▼                               │
│   ┌──────────────┐     ┌──────────────┐     ┌──────────────┐    │
│   │  恢复验证    │◀────│  实施修复    │◀────│  方案制定    │    │
│   │  (监控确认)  │     │  (操作执行)  │     │  (回滚/修复)  │    │
│   └──────────────┘     └──────────────┘     └──────────────┘    │
└─────────────────────────────────────────────────────────────────┘
```

### 1.2 常用工具速查表

| 工具/命令 | 用途 | 常用参数 |
|-----------|------|----------|
| `aws ecs describe-services` | 查看 ECS 服务状态 | `--cluster`, `--services` |
| `aws ecs describe-tasks` | 查看任务详情 | `--cluster`, `--tasks` |
| `aws logs tail` | 查看日志 | `--follow`, `--lines` |
| `aws cloudwatch get-metric-statistics` | 查看指标 | `--metric-name`, `--statistics` |
| `curl` / `httpie` | API 测试 | `-v`, `-H`, `-d` |
| `docker logs` | 本地容器日志 | `-f`, `--tail` |
| `docker exec` | 进入容器 | `-it`, `/bin/bash` |
| `terraform plan` | 预览变更 | `-var` |
| `terraform apply` | 应用变更 | `-auto-approve` |

## 2. 常见问题排查

### 2.1 服务无法访问

#### 症状
- API 请求超时或连接拒绝
- 健康检查失败
- ALB 返回 502/503/504 错误

#### 排查步骤

**步骤 1: 检查 ALB 状态**
```bash
# 查看 ALB
aws elbv2 describe-load-balancers \
  --names movie-sentiment-alb-production \
  --region us-east-1

# 查看目标组状态
aws elbv2 describe-target-groups \
  --names movie-sentiment-api-tg-production \
  --region us-east-1

# 查看目标健康状态
aws elbv2 describe-target-health \
  --target-group-arn arn:aws:elasticloadbalancing:us-east-1:123456789012:targetgroup/... \
  --region us-east-1
```

**可能原因:**
- 目标组端口配置错误 (应为 8000)
- 安全组未开放 8000 端口
- 健康检查路径配置错误 (应为 `/health`)

**步骤 2: 检查 ECS 服务状态**
```bash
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

**可能原因:**
- 没有运行中的任务 (desiredCount = 0)
- 任务不断重启 (crash loop)
- 镜像拉取失败

**步骤 3: 检查任务日志**
```bash
# 查看任务详情获取日志流前缀
aws ecs describe-tasks \
  --cluster movie-sentiment-cluster-production \
  --tasks $TASK_ARN \
  --query 'tasks[0].containers[*].name' \
  --region us-east-1

# 查看 CloudWatch 日志
aws logs tail /ecs/movie-sentiment-api-production \
  --follow \
  --region us-east-1
```

**常见错误日志:**
```
# 模型未加载
Model not loaded. Please train the model first.

# 端口绑定失败
OSError: [Errno 98] Address already in use

# 权限问题
Permission denied: '/app/models'
```

**步骤 4: 检查网络连接**
```bash
# 检查安全组
aws ec2 describe-security-groups \
  --group-ids sg-0123456789abcdef0 \
  --region us-east-1

# 检查 VPC 和子网
aws ec2 describe-subnets \
  --subnet-ids subnet-0123456789abcdef0 subnet-0123456789abcdef1 \
  --region us-east-1
```

#### 解决方案
| 问题 | 解决方案 |
|------|----------|
| 模型文件不存在 | 先运行训练脚本，或从备份恢复模型 |
| 安全组配置错误 | 更新安全组入站规则，开放 8000 端口 |
| 镜像拉取失败 | 检查 ECR 权限和镜像标签是否正确 |
| 健康检查路径错误 | 修改目标组健康检查路径为 `/health` |
| 任务不断重启 | 查看应用日志，修复代码错误或配置问题 |

---

### 2.2 模型预测错误

#### 症状
- 预测接口返回 500 错误
- 预测结果不符合预期
- 置信度始终为 0.5 或其他异常值

#### 排查步骤

**步骤 1: 查看预测请求日志**
```bash
# 查询包含错误的日志
aws logs start-query \
  --log-group-name /ecs/movie-sentiment-api-production \
  --start-time $(date -d '1 hour ago' +%s) \
  --end-time $(date +%s) \
  --query-string 'fields @timestamp, @message | filter @message like /predict/ or @message like /ERROR/' \
  --region us-east-1
```

**步骤 2: 测试 API 接口**
```bash
# 测试健康检查
curl -v http://$API_ENDPOINT/health

# 测试预测接口
curl -v -X POST http://$API_ENDPOINT/predict \
  -H "Content-Type: application/json" \
  -d '{"review": "This is a test review"}'

# 检查响应格式
curl -s http://$API_ENDPOINT/predict \
  -H "Content-Type: application/json" \
  -d '{"review": "Great movie!"}' | python -m json.tool
```

**步骤 3: 验证模型文件**
```bash
# 检查模型文件是否存在 (进入容器内部)
docker exec -it $CONTAINER_ID ls -la /app/models/

# 验证模型文件完整性
md5sum /app/models/baseline_model.joblib
```

**步骤 4: 本地复现问题**
```bash
# 本地启动服务
docker-compose up api

# 本地测试
curl http://localhost:8000/predict \
  -H "Content-Type: application/json" \
  -d '{"review": "Test review"}'

# 进入容器调试
docker-compose exec api python
>>> import joblib
>>> model = joblib.load('/app/models/baseline_model.joblib')
>>> vectorizer = joblib.load('/app/models/tfidf_vectorizer.joblib')
>>> text = vectorizer.transform(["test review"])
>>> model.predict(text)
```

#### 解决方案
| 问题 | 解决方案 |
|------|----------|
| 模型版本不兼容 | 使用相同版本的 scikit-learn 训练和部署 |
| 预处理逻辑不一致 | 确保训练和预测使用相同的文本清洗逻辑 |
| 模型文件损坏 | 从备份恢复或重新训练模型 |
| 请求格式错误 | 验证 JSON 格式和 Content-Type 头部 |

---

### 2.3 性能问题

#### 症状
- API 响应时间过长 (>2s)
- 并发请求时服务不稳定
- CPU/内存使用率持续过高

#### 排查步骤

**步骤 1: 查看性能指标**
```bash
# CPU 使用率
aws cloudwatch get-metric-statistics \
  --namespace AWS/ECS \
  --metric-name CPUUtilization \
  --dimensions Name=ClusterName,Value=movie-sentiment-cluster-production Name=ServiceName,Value=movie-sentiment-api-service-production \
  --start-time $(date -d '15 minutes ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date +%Y-%m-%dT%H:%M:%S) \
  --period 60 \
  --statistics Average Maximum \
  --region us-east-1

# 内存使用率
aws cloudwatch get-metric-statistics \
  --namespace AWS/ECS \
  --metric-name MemoryUtilization \
  --dimensions Name=ClusterName,Value=movie-sentiment-cluster-production Name=ServiceName,Value=movie-sentiment-api-service-production \
  --start-time $(date -d '15 minutes ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date +%Y-%m-%dT%H:%M:%S) \
  --period 60 \
  --statistics Average Maximum \
  --region us-east-1
```

**步骤 2: 分析请求模式**
```bash
# ALB 请求计数
aws cloudwatch get-metric-statistics \
  --namespace AWS/ApplicationELB \
  --metric-name RequestCount \
  --dimensions Name=LoadBalancer,Value=app/movie-sentiment-alb-production/abc123 \
  --start-time $(date -d '1 hour ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date +%Y-%m-%dT%H:%M:%S) \
  --period 60 \
  --statistics Sum \
  --region us-east-1

# 目标响应时间
aws cloudwatch get-metric-statistics \
  --namespace AWS/ApplicationELB \
  --metric-name TargetResponseTime \
  --dimensions Name=LoadBalancer,Value=app/movie-sentiment-alb-production/abc123 \
  --start-time $(date -d '15 minutes ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date +%Y-%m-%dT%H:%M:%S) \
  --period 60 \
  --statistics Average p90 p99 \
  --region us-east-1
```

**步骤 3: 应用性能剖析**
```bash
# 进入容器分析
docker exec -it $CONTAINER_ID bash

# 查看进程状态
top -H

# 分析 Python 进程 (需要安装 py-spy)
pip install py-spy
py-spy top --pid 1

# 单次请求性能分析
curl http://localhost:8000/predict \
  -H "Content-Type: application/json" \
  -d '{"review": "Test"}' \
  -w "\n时间: %{time_total}s\n"
```

#### 常见性能瓶颈分析

| 瓶颈类型 | 特征 | 优化方向 |
|----------|------|----------|
| **CPU 密集** | CPU > 70%, 用户时间高 | 优化预测逻辑，增加实例数 |
| **内存不足** | 内存使用率高, OOM 错误 | 增加任务内存配置 |
| **IO 等待** | IO wait 高 | 优化模型加载逻辑, 使用 SSD |
| **并发不足** | 连接数打满 | 增加 workers 数量或实例数 |

#### 解决方案

**优化 1: 调整工作进程数**
```bash
# 在 docker-compose.yml 或 ECS 任务定义中调整
command: ["gunicorn", "-w", "8", "-k", "uvicorn.workers.UvicornWorker", "-b", "0.0.0.0:8000", "src.api.main:app"]

# 建议: workers = CPU核心数 * 2 + 1
```

**优化 2: 增加任务资源**
```hcl
# 在 terraform/variables.tf 中调整
variable "instance_size" {
  default = {
    cpu    = "512"   # 0.5 vCPU
    memory = "1024"  # 1 GB
  }
}
```

**优化 3: 配置自动扩缩容**
```bash
# 基于 CPU 使用率自动扩缩容 (已在运维指南中说明)
```

---

### 2.4 部署失败

#### 症状
- CI/CD 流水线失败
- Terraform apply 失败
- ECS 服务无法稳定运行

#### 排查步骤

**步骤 1: 检查 CI/CD 日志**
- 访问 GitHub Actions 页面查看流水线执行日志
- 检查:
  - 代码检查是否通过
  - 测试是否通过
  - Docker 镜像构建是否成功
  - 镜像推送是否成功

**步骤 2: Terraform 错误排查**
```bash
# 查看详细错误信息
TF_LOG=DEBUG terraform apply -var "environment=production"

# 检查状态一致性
terraform state list
terraform state show aws_ecs_service.api

# 导入已存在的资源
terraform import aws_ecs_service.api arn:aws:ecs:...
```

**常见 Terraform 错误:**
```
# 依赖错误
Error: creating ECS Service: ... The specified target group does not exist

# 权限错误
Error: error creating Security Group: UnauthorizedOperation

# 资源已存在
Error: creating S3 Bucket: BucketAlreadyExists
```

**步骤 3: ECS 部署失败排查**
```bash
# 查看服务事件
aws ecs describe-services \
  --cluster movie-sentiment-cluster-production \
  --services movie-sentiment-api-service-production \
  --query 'services[0].events' \
  --region us-east-1

# 停止的任务详情
aws ecs list-tasks \
  --cluster movie-sentiment-cluster-production \
  --desired-status STOPPED \
  --region us-east-1

# 查看停止原因
aws ecs describe-tasks \
  --cluster movie-sentiment-cluster-production \
  --tasks $STOPPED_TASK_ARN \
  --query 'tasks[0].stoppedReason' \
  --region us-east-1
```

#### 解决方案
| 错误类型 | 解决方案 |
|----------|----------|
| BucketAlreadyExists | 修改 bucket 名称或使用已存在的 bucket |
| 镜像拉取失败 | 检查 ECR 权限、镜像标签和网络连通性 |
| 目标组不存在 | 先创建 ALB 和目标组，再创建 ECS 服务 |
| IAM 权限不足 | 更新 IAM 角色策略，添加所需权限 |
| 资源配额不足 | 申请 AWS 配额提升或清理无用资源 |

---

### 2.5 健康检查失败

#### 症状
- 服务不断被 ALB 重启
- ECS 事件显示 "unhealthy"
- CloudWatch 告警触发

#### 排查步骤

**步骤 1: 验证健康检查端点**
```bash
# 进入容器本地测试
docker exec -it $CONTAINER_ID curl http://localhost:8000/health

# 从其他实例测试
curl http://$TASK_IP:8000/health

# 查看健康检查详细响应
curl -v http://localhost:8000/health
```

**步骤 2: 检查健康检查配置**
```bash
# 查看目标组配置
aws elbv2 describe-target-groups \
  --names movie-sentiment-api-tg-production \
  --query 'TargetGroups[0].{Protocol:Protocol,Port:Port,Path:HealthCheckPath,Interval:HealthCheckIntervalSeconds,Timeout:HealthCheckTimeoutSeconds}' \
  --region us-east-1
```

**步骤 3: 检查应用启动时间**
```bash
# 查看应用日志，确认启动时间
aws logs tail /ecs/movie-sentiment-api-production \
  --lines 50 \
  --region us-east-1

# 检查健康检查的 StartPeriod
aws ecs describe-services \
  --cluster movie-sentiment-cluster-production \
  --services movie-sentiment-api-service-production \
  --query 'services[0].loadBalancers[0]' \
  --region us-east-1
```

#### 健康检查参数建议

| 参数 | 建议值 | 说明 |
|------|--------|------|
| 协议 | HTTP | 使用 HTTP 而非 TCP |
| 路径 | `/health` | 返回 JSON 格式健康状态 |
| 端口 | `traffic-port` | 使用容器端口 |
| 超时时间 | 5s | 单次检查超时 |
| 间隔时间 | 30s | 检查间隔 |
| 健康阈值 | 2 次 | 连续成功次数 |
| 不健康阈值 | 3 次 | 连续失败次数 |
| 启动宽限期 | 60s | 启动后延迟检查 |

#### 解决方案
| 问题 | 解决方案 |
|------|----------|
| 健康检查端口错误 | 确保容器在 8000 端口监听 |
| 健康检查路径错误 | 修改为 `/health` |
| 应用启动过慢 | 增加启动宽限期 (StartPeriod) |
| 模型加载失败 | 检查模型文件和启动日志 |

## 3. 高级诊断技术

### 3.1 进入容器调试

```bash
# 获取任务 ID 和容器 ID
TASK_ARN=$(aws ecs list-tasks --cluster movie-sentiment-cluster-production --query 'taskArns[0]' --output text --region us-east-1)

# 使用 ECS Exec 进入容器 (需要先配置执行角色)
aws ecs execute-command \
  --cluster movie-sentiment-cluster-production \
  --task $TASK_ARN \
  --container api \
  --interactive \
  --command "/bin/bash" \
  --region us-east-1

# 配置 ECS Exec (首次使用需要)
aws ecs update-service \
  --cluster movie-sentiment-cluster-production \
  --service movie-sentiment-api-service-production \
  --enable-execute-command \
  --region us-east-1
```

### 3.2 网络抓包分析

```bash
# 在容器内抓包 (需要特权模式或 CAP_NET_RAW)
docker exec -it $CONTAINER_ID tcpdump -i any port 8000 -w /tmp/capture.pcap

# 复制到本地分析
docker cp $CONTAINER_ID:/tmp/capture.pcap ./
wireshark ./capture.pcap
```

### 3.3 Python 应用性能剖析

```bash
# 使用 py-spy 采样分析
pip install py-spy

# 实时查看函数调用
py-spy top --pid $PYTHON_PID

# 生成火焰图
py-spy record -o profile.svg --pid $PYTHON_PID

# 单次请求分析
py-spy record -o request.svg -- curl http://localhost:8000/predict -d '{"review": "test"}'
```

### 3.4 分布式追踪 (可选)

```python
# 在 FastAPI 中集成 OpenTelemetry
from opentelemetry.instrumentation.fastapi import FastAPIInstrumentor
from opentelemetry.instrumentation.requests import RequestsInstrumentor

app = FastAPI()

# 启用追踪
FastAPIInstrumentor.instrument_app(app)
RequestsInstrumentor().instrument()
```

## 4. 紧急恢复流程

### 4.1 服务完全不可用

#### 恢复步骤:
1. **立即回滚到上一个稳定版本**
   ```bash
   # 列出任务定义
   aws ecs list-task-definitions --family-prefix movie-sentiment-api-production --sort DESC

   # 回滚到前一版本 (版本号递减)
   aws ecs update-service \
     --cluster movie-sentiment-cluster-production \
     --service movie-sentiment-api-service-production \
     --task-definition movie-sentiment-api-production:PREVIOUS_REV \
     --force-new-deployment \
     --region us-east-1
   ```

2. **如果回滚无效，临时扩容**
   ```bash
   # 增加实例数
   aws ecs update-service \
     --cluster movie-sentiment-cluster-production \
     --service movie-sentiment-api-service-production \
     --desired-count 10 \
     --region us-east-1
   ```

3. **检查是否为基础设施问题**
   - 查看 AWS 服务健康状态仪表板
   - 检查 VPC、子网、NAT Gateway 状态
   - 验证 ECR、S3 等依赖服务

4. **恢复后**
   - 持续监控 30 分钟
   - 记录事件时间线和根本原因
   - 制定预防措施

### 4.2 数据损坏/丢失

#### 模型文件损坏恢复:
```bash
# 1. 停止服务写入
aws ecs update-service \
  --cluster movie-sentiment-cluster-production \
  --service movie-sentiment-api-service-production \
  --desired-count 0 \
  --region us-east-1

# 2. 列出备份
aws s3 ls s3://movie-sentiment-models-production/backup/

# 3. 恢复最新备份
LATEST=$(aws s3 ls s3://movie-sentiment-models-production/backup/ | sort | tail -1 | awk '{print $4}')
aws s3 cp s3://movie-sentiment-models-production/backup/$LATEST /tmp/

# 4. 解压/复制到正确位置
unzip /tmp/$LATEST -d /tmp/models/
aws s3 sync /tmp/models/ s3://movie-sentiment-models-production/models/

# 5. 重启服务
aws ecs update-service \
  --cluster movie-sentiment-cluster-production \
  --service movie-sentiment-api-service-production \
  --desired-count 2 \
  --force-new-deployment \
  --region us-east-1
```

### 4.3 安全事件响应

#### 疑似被攻击时的响应流程:

1. **隔离受影响资源**
   ```bash
   # 更新安全组，只允许运维 IP 访问
   aws ec2 revoke-security-group-ingress \
     --group-id sg-0123456789abcdef0 \
     --protocol tcp \
     --port 80 \
     --cidr 0.0.0.0/0 \
     --region us-east-1

   aws ec2 authorize-security-group-ingress \
     --group-id sg-0123456789abcdef0 \
     --protocol tcp \
     --port 80 \
     --cidr YOUR_IP/32 \
     --region us-east-1
   ```

2. **收集取证信息**
   - 保存所有日志 (CloudWatch Logs 导出到 S3)
   - 捕获内存镜像 (如必要)
   - 记录可疑活动时间线

3. **清除威胁**
   - 停止所有可疑任务
   - 部署全新的、干净的实例
   - 轮换所有密钥和密码

4. **恢复服务**
   - 从已知安全的备份恢复
   - 重新部署验证过的镜像版本
   - 逐步恢复网络访问

## 5. 问题 escalate 路径

### 5.1 内部升级流程

```
┌─────────────────────────────────────────────────────────────────┐
│                        问题升级路径                                │
│                                                                 │
│  一线工程师                                      CTO/技术负责人    │
│     │     30分钟未解决              2小时未解决            │       │
│     ├──────────────────────────► 架构师 ───────────────────►       │
│     │                              │                            │
│     │ 15分钟未解决                 │ 1小时未解决                │
│     └──────────────────────────►  资深工程师  ───────────────────► │
│                                                                 │
│  SLA:  P1  < 15分钟响应    P2  < 30分钟响应    P3 < 2小时         │
└─────────────────────────────────────────────────────────────────┘
```

### 5.2 AWS 支持渠道

| 问题级别 | 响应 SLA | 支持渠道 |
|----------|----------|----------|
| 生产系统完全不可用 (P1) | < 1 小时 | AWS Support Center → 紧急案例 |
| 严重性能问题/部分功能不可用 (P2) | < 4 小时 | AWS Support Center → 高优先级 |
| 一般性问题/配置咨询 (P3) | 12 - 24 小时 | AWS Support Center → 普通案例 |
| 账单/账户问题 | 视情况而定 | AWS 账单和成本管理控制台 |

### 5.3 联系信息

| 角色 | 联系信息 | 职责 |
|------|----------|------|
| DevOps 工程师 | devops@example.com | 基础设施、部署问题 |
| 后端开发 | backend@example.com | API、模型问题 |
| AWS 账户管理员 | admin@example.com | 账号、权限、配额问题 |
| 紧急联系人 | oncall@example.com | P1 级别的紧急问题 |

## 6. 故障预防建议

### 6.1 定期演练

| 演练类型 | 频率 | 参与方 |
|----------|------|--------|
| 故障模拟演练 | 每季度 | 整个技术团队 |
| 灾难恢复演练 | 每半年 | DevOps + 管理层 |
| 部署回滚演练 | 每月 | DevOps + 开发 |

### 6.2 监控告警优化建议

| 建议 | 说明 |
|------|------|
| **避免告警疲劳** | 只配置有行动指导意义的告警 |
| **设置合理阈值** | 基于历史数据设置，避免误报 |
| **告警分级** | P1/P2/P3 不同级别不同通知渠道 |
| **自动恢复** | 对于已知故障模式，配置自动恢复 |
| **告警上下文** | 告警中包含相关日志/指标链接 |

### 6.3 容量规划

| 指标 | 预警阈值 | 扩容阈值 |
|------|----------|----------|
| CPU 使用率 | > 60% 持续 10 分钟 | > 70% 持续 5 分钟 |
| 内存使用率 | > 70% 持续 10 分钟 | > 80% 持续 5 分钟 |
| 响应时间 p95 | > 500ms | > 1s |
| 错误率 | > 0.1% | > 1% |
