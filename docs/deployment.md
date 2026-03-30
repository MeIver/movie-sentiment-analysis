# 部署流程文档

## 1. 部署概述

### 1.1 部署环境
| 环境 | 用途 | 触发条件 |
|------|------|----------|
| Dev | 开发测试 | Push到develop分支 |
| Staging | 预发布测试 | PR合并到main分支 |
| Production | 生产环境 | 打Tag发布 |

### 1.2 部署流程图
```
┌─────────┐    ┌─────────┐    ┌─────────┐    ┌─────────┐
│  Code   │ → │  Build  │ → │  Test   │ → │ Deploy  │
│  Push   │    │  Image  │    │  & Scan │    │ to Env  │
└─────────┘    └─────────┘    └─────────┘    └─────────┘
     │              │              │              │
     ▼              ▼              ▼              ▼
┌─────────┐    ┌─────────┐    ┌─────────┐    ┌─────────┐
│  Lint   │    │ Docker  │    │  Unit   │    │Terraform│
│  Check  │    │  Build  │    │  Test   │    │  Apply  │
└─────────┘    └─────────┘    └─────────┘    └─────────┘
                                    │
                                    ▼
                              ┌─────────┐
                              │  E2E    │
                              │  Test   │
                              └─────────┘
```

## 2. 前置要求

### 2.1 工具安装
```bash
# AWS CLI
pip install awscli
aws configure

# Terraform
# 下载: https://developer.hashicorp.com/terraform/downloads
terraform version  # >= 1.5.0

# Docker
docker version  # >= 20.0.0

# kubectl (可选)
pip install kubectl
```

### 2.2 权限配置
```bash
# 配置AWS凭证
export AWS_ACCESS_KEY_ID=your_access_key
export AWS_SECRET_ACCESS_KEY=your_secret_key
export AWS_REGION=us-east-1

# 验证权限
aws sts get-caller-identity
```

### 2.3 环境变量
```bash
# 创建.env文件
cat > .env << EOF
AWS_REGION=us-east-1
ENVIRONMENT=dev
PROJECT_NAME=sentiment-analysis
ECR_REPOSITORY=sentiment-analysis
S3_BUCKET=sentiment-model-artifacts
EOF
```

## 3. 首次部署

### 3.1 基础设施初始化

#### 步骤1: 创建Terraform后端存储
```bash
# 创建S3存储桶用于Terraform状态
aws s3 mb s3://sentiment-terraform-state --region us-east-1

# 启用版本控制
aws s3api put-bucket-versioning \
    --bucket sentiment-terraform-state \
    --versioning-configuration Status=Enabled

# 创建DynamoDB表用于状态锁定
aws dynamodb create-table \
    --table-name terraform-state-lock \
    --attribute-definitions AttributeName=LockID,AttributeType=S \
    --key-schema AttributeName=LockID,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST
```

#### 步骤2: 初始化Terraform
```bash
cd infrastructure/terraform

# 初始化
terraform init

# 创建工作区
terraform workspace new dev
terraform workspace new staging
terraform workspace new prod

# 选择工作区
terraform workspace select dev
```

#### 步骤3: 部署基础设施
```bash
# 查看执行计划
terraform plan -var-file=terraform.tfvars

# 应用变更
terraform apply -var-file=terraform.tfvars

# 查看输出
terraform output
```

### 3.2 应用部署

#### 方式1: 使用部署脚本
```bash
# 完整部署
./scripts/deploy.sh deploy -e dev -t v1.0.0

# 仅构建镜像
./scripts/deploy.sh build -e dev -t v1.0.0

# 查看状态
./scripts/deploy.sh status -e dev
```

#### 方式2: 手动部署
```bash
# 1. 构建镜像
docker build -t sentiment-analysis:v1.0.0 .

# 2. 登录ECR
aws ecr get-login-password | docker login --username AWS --password-stdin <account>.dkr.ecr.us-east-1.amazonaws.com

# 3. 标记并推送
docker tag sentiment-analysis:v1.0.0 <account>.dkr.ecr.us-east-1.amazonaws.com/sentiment-analysis:v1.0.0
docker push <account>.dkr.ecr.us-east-1.amazonaws.com/sentiment-analysis:v1.0.0

# 4. 更新ECS服务
aws ecs update-service \
    --cluster sentiment-analysis-dev-cluster \
    --service sentiment-analysis-dev-service \
    --force-new-deployment
```

## 4. 日常部署

### 4.1 开发环境部署
```bash
# 自动触发 (Push到develop分支)
# 或手动触发
./scripts/deploy.sh deploy -e dev
```

### 4.2 预发布环境部署
```bash
# 合并PR后自动部署
# 或手动触发
./scripts/deploy.sh deploy -e staging
```

### 4.3 生产环境部署
```bash
# 1. 打Tag
git tag -a v1.0.0 -m "Release v1.0.0"
git push origin v1.0.0

# 2. 自动触发部署
# 或手动触发
./scripts/deploy.sh deploy -e prod -t v1.0.0
```

## 5. CI/CD流水线

### 5.1 GitHub Actions工作流

#### 持续集成 (ci-cd.yml)
```yaml
触发条件:
  - Push到main/develop分支
  - PR到main/develop分支
  - 打Tag

任务流程:
  1. Lint (代码检查)
     - Black格式检查
     - Flake8代码风格
     - MyPy类型检查

  2. Test (测试)
     - 单元测试
     - 覆盖率报告
     - 安全扫描

  3. Build (构建)
     - Docker镜像构建
     - 推送到ECR
     - 漏洞扫描

  4. Deploy (部署)
     - Dev环境自动部署
     - Staging自动部署
     - Production手动审批
```

#### 模型训练 (model-training.yml)
```yaml
触发条件:
  - 手动触发
  - 定时触发 (每周日)

任务流程:
  1. 数据验证
  2. 模型训练
  3. 模型评估
  4. 模型注册
```

### 5.2 部署策略

#### 蓝绿部署
```bash
# 1. 部署新版本 (Green)
terraform apply -var="green_weight=100" -var="blue_weight=0"

# 2. 验证新版本
./scripts/health-check.sh https://green-api.example.com

# 3. 切换流量
terraform apply -var="green_weight=0" -var="blue_weight=100"

# 4. 保留旧版本 (24小时后销毁)
```

#### 金丝雀发布
```bash
# 1. 部署新版本，10%流量
terraform apply -var="canary_weight=10"

# 2. 监控指标 (15分钟)
# - 错误率
# - 响应时间
# - 业务指标

# 3. 逐步增加流量
terraform apply -var="canary_weight=50"
# ...
terraform apply -var="canary_weight=100"
```

## 6. 配置管理

### 6.1 环境配置
```bash
# 开发环境
infrastructure/terraform/environments/dev.tfvars

# 预发布环境
infrastructure/terraform/environments/staging.tfvars

# 生产环境
infrastructure/terraform/environments/prod.tfvars
```

### 6.2 密钥管理
```bash
# 创建密钥
aws secretsmanager create-secret \
    --name sentiment-analysis/dev/api-key \
    --secret-string '{"api_key":"secret-value"}'

# 更新密钥
aws secretsmanager put-secret-value \
    --secret-id sentiment-analysis/dev/api-key \
    --secret-string '{"api_key":"new-secret"}'
```

### 6.3 配置热更新
```bash
# 更新环境变量
aws ecs update-service \
    --cluster sentiment-analysis-dev-cluster \
    --service sentiment-analysis-dev-service \
    --force-new-deployment
```

## 7. 验证部署

### 7.1 健康检查
```bash
# 使用健康检查脚本
./scripts/health-check.sh https://api.example.com

# 手动检查
curl https://api.example.com/health
```

### 7.2 功能测试
```bash
# 测试预测API
curl -X POST https://api.example.com/predict \
  -H "Content-Type: application/json" \
  -d '{"text": "This movie is great!"}'

# 批量预测
curl -X POST https://api.example.com/predict/batch \
  -H "Content-Type: application/json" \
  -d '["Movie 1", "Movie 2", "Movie 3"]'
```

### 7.3 性能测试
```bash
# 使用Apache Bench
ab -n 1000 -c 10 https://api.example.com/health

# 使用k6
cat > load-test.js << EOF
import http from 'k6/http';
import { check } from 'k6';

export let options = {
  stages: [
    { duration: '2m', target: 100 },
    { duration: '5m', target: 100 },
    { duration: '2m', target: 200 },
    { duration: '5m', target: 200 },
    { duration: '2m', target: 0 },
  ],
};

export default function() {
  let response = http.post('https://api.example.com/predict', {
    text: 'This is a test review'
  });
  check(response, {
    'status is 200': (r) => r.status === 200,
    'response time < 500ms': (r) => r.timings.duration < 500,
  });
}
EOF
k6 run load-test.js
```

## 8. 回滚操作

### 8.1 自动回滚
```bash
# 部署失败自动回滚已配置在ECS中
# 通过deployment_circuit_breaker实现
```

### 8.2 手动回滚
```bash
# 使用部署脚本
./scripts/deploy.sh rollback -e prod

# 手动回滚
aws ecs update-service \
    --cluster sentiment-analysis-prod-cluster \
    --service sentiment-analysis-prod-service \
    --task-definition sentiment-analysis-prod:PREVIOUS_REVISION
```

### 8.3 Terraform回滚
```bash
# 查看历史版本
terraform state list

# 回滚到特定版本
git checkout <commit-hash>
terraform apply
```

## 9. 清理资源

### 9.1 销毁环境
```bash
# 使用部署脚本
./scripts/deploy.sh destroy -e dev

# 手动销毁
cd infrastructure/terraform
terraform workspace select dev
terraform destroy -var-file=environments/dev.tfvars
```

### 9.2 清理镜像
```bash
# 删除ECR中旧的镜像
aws ecr batch-delete-image \
    --repository-name sentiment-analysis \
    --image-ids imageTag=old-tag
```

## 10. 故障排查

### 10.1 查看日志
```bash
# ECS任务日志
aws logs tail /ecs/sentiment-analysis-dev --follow

# 特定任务日志
aws logs get-log-events \
    --log-group-name /ecs/sentiment-analysis-dev \
    --log-stream-name <task-id>
```

### 10.2 查看事件
```bash
# ECS服务事件
aws ecs describe-services \
    --cluster sentiment-analysis-dev-cluster \
    --services sentiment-analysis-dev-service \
    --query 'services[0].events'
```

### 10.3 常见问题
详见 [故障排查手册](./troubleshooting.md)
