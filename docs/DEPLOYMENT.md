# 部署流程文档

## 1. 部署准备

### 1.1 环境要求

#### 1.1.1 本地开发环境
| 工具 | 版本要求 | 安装方式 |
|------|----------|----------|
| Docker | >= 20.10 | [官方下载](https://www.docker.com/products/docker-desktop/) |
| Docker Compose | >= 2.0 | 随 Docker Desktop 安装 |
| Python | >= 3.10 | [官方下载](https://www.python.org/downloads/) |
| Git | >= 2.0 | [官方下载](https://git-scm.com/downloads) |

#### 1.1.2 生产环境部署工具
| 工具 | 版本要求 | 安装方式 |
|------|----------|----------|
| AWS CLI | >= 2.0 | `pip install awscli` 或 [官方下载](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) |
| Terraform | >= 1.5 | [官方下载](https://developer.hashicorp.com/terraform/downloads) |
| jq | >= 1.6 | 可选，用于解析 JSON 输出 |

### 1.2 前置条件

#### 1.2.1 AWS 账号配置
1. 拥有一个 AWS 账号
2. 创建具有以下权限的 IAM 用户:
   - AmazonECS_FullAccess
   - AmazonS3FullAccess
   - AmazonVPCFullAccess
   - AmazonEC2ContainerRegistryFullAccess
   - CloudWatchLogsFullAccess
   - IAMFullAccess (用于创建角色)

3. 配置 AWS CLI:
   ```bash
   aws configure
   # 输入 AWS Access Key ID
   # 输入 AWS Secret Access Key
   # 输入 Default region name (如: us-east-1)
   # 输入 Default output format (如: json)
   ```

#### 1.2.2 GitHub 配置
1. Fork 或克隆项目到你的 GitHub 账号
2. 设置以下 GitHub Secrets (用于 CI/CD):
   - `AWS_ACCESS_KEY_ID`: AWS 访问密钥 ID
   - `AWS_SECRET_ACCESS_KEY`: AWS 秘密访问密钥
   - `AWS_REGION`: AWS 区域 (如: us-east-1)

#### 1.2.3 域名和证书 (可选)
如果需要 HTTPS 访问:
1. 在 Route53 或其他域名服务商注册域名
2. 在 AWS Certificate Manager 申请 SSL 证书
3. 验证域名所有权

### 1.3 项目初始化

```bash
# 克隆项目
git clone https://github.com/your-username/movie-sentiment-analysis.git
cd movie-sentiment-analysis

# 创建环境变量文件
cp .env.example .env
# 编辑 .env 文件，根据需要修改配置

# 创建必要的目录
mkdir -p models data logs
```

## 2. 本地开发环境部署

### 2.1 使用 Docker Compose

#### 2.1.1 启动开发环境
```bash
# Linux/Mac
./scripts/local-dev.sh start

# Windows PowerShell
.\scripts\local-dev.ps1 start
```

#### 2.1.2 验证服务
服务启动后，可以通过以下地址访问:
- API 服务: http://localhost:8000
- API 文档: http://localhost:8000/docs
- Jupyter Notebook: http://localhost:8888?token=dev123

#### 2.1.3 测试 API
```bash
# 健康检查
curl http://localhost:8000/health

# 情感分析预测
curl -X POST http://localhost:8000/predict \
  -H "Content-Type: application/json" \
  -d '{"review": "This movie is absolutely fantastic! The acting was superb."}'
```

#### 2.1.4 常用命令
```bash
# 查看日志
./scripts/local-dev.sh logs

# 进入容器 shell
./scripts/local-dev.sh shell

# 停止服务
./scripts/local-dev.sh stop

# 清理环境
./scripts/local-dev.sh clean
```

### 2.2 模型训练

#### 2.2.1 使用 Docker 训练
```bash
# 自动下载数据集并训练
./scripts/local-dev.sh train

# 或手动执行
docker-compose run --rm dev python src/train.py --download
```

#### 2.2.2 手动准备数据
如果已有数据集:
```bash
# 将 CSV 文件放入 data 目录
cp /path/to/your/IMDB\ Dataset.csv data/

# 运行训练
docker-compose run --rm dev python src/train.py
```

训练完成后，模型文件将保存在 `models/` 目录下。

### 2.3 本地测试

```bash
# 运行单元测试
docker-compose run --rm test

# 或手动运行
docker-compose run --rm dev python -m pytest tests/ -v

# 运行代码检查
docker-compose run --rm dev flake8 src/
docker-compose run --rm dev black --check src/
```

## 3. 生产环境部署

### 3.1 部署架构

生产环境采用高可用架构，部署在 AWS ECS Fargate 上:

```
┌─────────────────────────────────────────────────────────────────┐
│                      生产环境部署架构                              │
│                                                                 │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │                     Application Load Balancer            │   │
│  │  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────┐ │   │
│  │  │  AZ1     │  │   AZ2    │  │   AZ3    │  │ HTTPS    │ │   │
│  │  │ Listener│  │ Listener │  │ Listener │  │ 443      │ │   │
│  │  └──────────┘  └──────────┘  └──────────┘  └──────────┘ │   │
│  └─────────────────────────────────────────────────────────┘   │
│                              │                                  │
│                              ▼                                  │
│  ┌─────────────────────────────────────────────────────────┐   │
│  │                        ECS Cluster                      │   │
│  │  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────┐ │   │
│  │  │   API    │  │   API    │  │   API    │  │   API    │ │   │
│  │  │ Instance │  │ Instance │  │ Instance │  │ Instance │ │   │
│  │  │   AZ1    │  │   AZ2    │  │   AZ3    │  │  Scale   │ │   │
│  │  └──────────┘  └──────────┘  └──────────┘  └──────────┘ │   │
│  │                       Auto Scaling                      │   │
│  └─────────────────────────────────────────────────────────┘   │
│                              │                                  │
│                              ▼                                  │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────┐         │
│  │   S3     │  │CloudWatch│  │   ECR    │  │ Secrets  │         │
│  │  模型    │  │   日志   │  │  镜像     │  │  Manager  │         │
│  │  存储    │  │   监控   │  │  仓库     │  │  配置    │         │
│  └──────────┘  └──────────┘  └──────────┘  └──────────┘         │
└─────────────────────────────────────────────────────────────────┘
```

### 3.2 部署步骤

#### 3.2.1 手动部署

```bash
# 1. 配置 AWS CLI (如未配置)
aws configure

# 2. 初始化 Terraform
cd terraform
terraform init

# 3. 选择工作空间 (environment: development/staging/production)
terraform workspace select production || terraform workspace new production

# 4. 预览变更
terraform plan -var "environment=production"

# 5. 部署基础设施
terraform apply -var "environment=production" -auto-approve

# 6. 构建并推送 Docker 镜像 (回到项目根目录)
cd ..
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGION=us-east-1
ECR_REPOSITORY="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com/movie-sentiment-api-production"

# 登录 ECR
aws ecr get-login-password --region $REGION | docker login --username AWS --password-stdin "${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com"

# 构建并推送
docker build -t movie-sentiment-api .
docker tag movie-sentiment-api:latest $ECR_REPOSITORY:latest
docker push $ECR_REPOSITORY:latest

# 7. 更新 ECS 服务
aws ecs update-service \
  --cluster movie-sentiment-cluster-production \
  --service movie-sentiment-api-service-production \
  --force-new-deployment \
  --region $REGION
```

#### 3.2.2 使用部署脚本

```bash
# Linux/Mac
chmod +x scripts/deploy.sh
./scripts/deploy.sh production us-east-1

# Windows PowerShell
.\scripts\deploy.ps1 -Environment production -Region us-east-1
```

### 3.3 CI/CD 自动部署

#### 3.3.1 流水线触发条件
| 事件 | 触发动作 | 部署环境 |
|------|----------|----------|
| Push to develop | 完整 CI 流程 | development |
| Push to main | 完整 CI 流程 | staging (手动触发) |
| Release 创建 | 完整 CI + 部署 | production |
| Pull Request | 代码检查 + 测试 | - |

#### 3.3.2 配置 GitHub Secrets
在 GitHub 项目设置中添加以下 Secrets:
- `AWS_ACCESS_KEY_ID`: AWS 访问密钥 ID
- `AWS_SECRET_ACCESS_KEY`: AWS 秘密访问密钥
- `AWS_REGION`: AWS 区域 (如: us-east-1)

#### 3.3.3 配置 GitHub Environments
1. 在项目设置中创建 Environments: `development`, `staging`, `production`
2. 为 production 环境配置所需的 reviewers
3. 可选：配置环境级别的 Secrets

### 3.4 部署验证

#### 3.4.1 验证基础设施
```bash
cd terraform

# 查看 Terraform 输出
terraform output

# 查看 API 端点
echo "API Endpoint: $(terraform output -raw api_endpoint)"
```

#### 3.4.2 验证服务状态
```bash
# 查看 ECS 集群状态
aws ecs describe-clusters --clusters movie-sentiment-cluster-production --region us-east-1

# 查看服务状态
aws ecs describe-services \
  --cluster movie-sentiment-cluster-production \
  --services movie-sentiment-api-service-production \
  --region us-east-1

# 查看任务列表
aws ecs list-tasks \
  --cluster movie-sentiment-cluster-production \
  --service-name movie-sentiment-api-service-production \
  --region us-east-1
```

#### 3.4.3 验证 API 服务
```bash
API_ENDPOINT=$(terraform -chdir=terraform output -raw api_endpoint)

# 健康检查
curl $API_ENDPOINT/health

# 测试预测
curl -X POST $API_ENDPOINT/predict \
  -H "Content-Type: application/json" \
  -d '{"review": "Great movie! I really enjoyed it."}'
```

#### 3.4.4 查看日志
```bash
# 查看最新日志
aws logs tail /ecs/movie-sentiment-api-production --region us-east-1

# 实时跟踪日志
aws logs tail /ecs/movie-sentiment-api-production --follow --region us-east-1
```

## 4. 多环境部署策略

### 4.1 环境隔离设计

| 环境 | 用途 | 数据 | 配置 | 可访问性 |
|------|------|------|------|----------|
| **Development** | 开发测试 | 开发数据集 | debug 模式 | 开发团队 |
| **Staging** | 预发布验证 | 生产数据快照 | 生产配置 | 内部团队 |
| **Production** | 生产服务 | 真实生产数据 | 最优配置 | 公开 |

### 4.2 部署流程

```
┌─────────────────────────────────────────────────────────────────┐
│                        多环境部署流程                              │
│                                                                 │
│   ┌──────────┐     ┌──────────┐     ┌──────────┐     ┌──────────┐
│   │   开发   │────▶│   测试   │────▶│  预发布  │────▶│  生产    │
│   │ Development│   │   CI     │   │ Staging  │   │Production│
│   │  本地开发 │   │  自动化   │   │   UAT    │   │   正式   │
│   │  快速迭代 │   │   验证    │   │   回归   │   │   服务   │
│   └──────────┘     └──────────┘     └──────────┘     └──────────┘
│         │                │                │                │
│         ▼                ▼                ▼                ▼
│   develop 分支       PR 检查        main 分支        Release 标签
│   自动部署           测试通过        手动部署          自动部署
│   到 Dev 环境        可合并          到 Staging        到 Production
└─────────────────────────────────────────────────────────────────┘
```

### 4.3 配置管理

#### 4.3.1 环境变量配置

| 变量 | Development | Staging | Production |
|------|-------------|---------|------------|
| `ENV` | `development` | `staging` | `production` |
| `LOG_LEVEL` | `DEBUG` | `INFO` | `INFO` |
| `WORKERS` | `2` | `4` | `4` |
| `desired_count` | `2` | `2` | `3+` |
| `instance_size` | `256/512` | `256/512` | `512/1024` |

#### 4.3.2 Terraform Workspace
```bash
# 列出所有工作空间
terraform workspace list

# 创建/切换到开发环境
terraform workspace select development || terraform workspace new development

# 创建/切换到预发布环境
terraform workspace select staging || terraform workspace new staging

# 创建/切换到生产环境
terraform workspace select production || terraform workspace new production
```

#### 4.3.3 各环境独立部署
```bash
# 部署到开发环境
terraform workspace select development
terraform apply -var "environment=development"

# 部署到预发布环境
terraform workspace select staging
terraform apply -var "environment=staging"

# 部署到生产环境
terraform workspace select production
terraform apply -var "environment=production"
```

## 5. 配置管理

### 5.1 应用配置

#### 5.1.1 环境变量
所有配置通过环境变量管理，不硬编码在代码中:

| 环境变量 | 说明 | 默认值 |
|----------|------|--------|
| `ENV` | 环境名称 | `development` |
| `PYTHONPATH` | Python 模块路径 | `/app` |
| `API_HOST` | API 监听地址 | `0.0.0.0` |
| `API_PORT` | API 监听端口 | `8000` |
| `WORKERS` | Gunicorn 工作进程数 | `4` |
| `MODEL_PATH` | 模型文件路径 | `models/baseline_model.joblib` |
| `VECTORIZER_PATH` | Vectorizer 路径 | `models/tfidf_vectorizer.joblib` |
| `LOG_LEVEL` | 日志级别 | `INFO` |
| `AWS_REGION` | AWS 区域 | `us-east-1` |
| `S3_MODEL_BUCKET` | S3 模型桶 | - |

#### 5.1.2 配置加载优先级
1. 环境变量 (最高优先级)
2. `.env` 文件
3. 默认值 (最低优先级)

### 5.2 敏感信息管理

#### 5.2.1 本地开发
使用 `.env` 文件管理敏感信息，**不要提交到版本控制**。`.gitignore` 已配置忽略 `.env` 文件。

#### 5.2.2 AWS 生产环境
使用 AWS Secrets Manager 或 Parameter Store:

```bash
# 存储密钥
aws secretsmanager create-secret \
  --name /movie-sentiment/production/db-password \
  --secret-string "your-db-password" \
  --region us-east-1

# 获取密钥
aws secretsmanager get-secret-value \
  --secret-id /movie-sentiment/production/db-password \
  --region us-east-1
```

#### 5.2.3 ECS 任务角色配置
在 Terraform 中配置任务角色以访问 Secrets Manager:

```hcl
resource "aws_iam_role_policy_attachment" "secrets_manager" {
  role       = aws_iam_role.ecs_task_execution_role.name
  policy_arn = "arn:aws:iam::aws:policy/SecretsManagerReadWrite"
}
```

## 6. 域名与 SSL 配置 (可选)

### 6.1 配置 ALB HTTPS 监听器

```hcl
# 在 Terraform 中添加以下配置 (需要先申请 ACM 证书)

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.main.arn
  port              = "443"
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-2016-08"
  certificate_arn   = "arn:aws:acm:us-east-1:123456789012:certificate/..."

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.api.arn
  }
}

# HTTP 重定向到 HTTPS
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type = "redirect"

    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}
```

### 6.2 配置 Route53 域名

```hcl
data "aws_route53_zone" "main" {
  name         = "example.com"
  private_zone = false
}

resource "aws_route53_record" "api" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = "api.example.com"
  type    = "A"

  alias {
    name                   = aws_lb.main.dns_name
    zone_id                = aws_lb.main.zone_id
    evaluate_target_health = true
  }
}
```

## 7. 模型更新部署

### 7.1 训练新模型

```bash
# 使用开发环境训练新模型
./scripts/local-dev.sh train

# 或在生产环境机器上训练
python src/train.py --data-path /path/to/new/data.csv
```

### 7.2 上传模型到 S3

```bash
aws s3 cp models/baseline_model.joblib s3://movie-sentiment-models-production/models/
aws s3 cp models/tfidf_vectorizer.joblib s3://movie-sentiment-models-production/models/
```

### 7.3 更新应用配置

修改 ECS 任务定义以从 S3 加载模型，或在应用启动时从 S3 下载最新模型。

### 7.4 滚动更新

```bash
# 更新 ECS 服务以使用新配置
aws ecs update-service \
  --cluster movie-sentiment-cluster-production \
  --service movie-sentiment-api-service-production \
  --force-new-deployment \
  --region us-east-1
```

ECS 将执行滚动更新，逐步替换运行中的任务，确保无停机。

## 8. 部署回滚

### 8.1 ECS 服务回滚

```bash
# 列出任务定义的历史版本
aws ecs list-task-definitions \
  --family-prefix movie-sentiment-api-production \
  --sort DESC \
  --region us-east-1

# 回滚到上一个版本 (假设当前是 v2，要回滚到 v1)
aws ecs update-service \
  --cluster movie-sentiment-cluster-production \
  --service movie-sentiment-api-service-production \
  --task-definition movie-sentiment-api-production:1 \
  --force-new-deployment \
  --region us-east-1
```

### 8.2 Terraform 基础设施回滚

```bash
cd terraform

# 查看 Terraform 状态历史
terraform state list

# 回滚到之前的 Terraform 版本 (使用 git)
git checkout HEAD~1 terraform/

# 重新应用
terraform apply -var "environment=production"
```

### 8.3 Docker 镜像回滚

```bash
# 列出镜像标签
aws ecr list-images \
  --repository-name movie-sentiment-api-production \
  --region us-east-1

# 更新任务定义以使用旧镜像
# 然后重新部署服务
```
