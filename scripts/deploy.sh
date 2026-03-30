#!/bin/bash
# 部署脚本

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

ENV="${1:-development}"
REGION="${2:-us-east-1}"
PROJECT_NAME="movie-sentiment"

echo "=== 部署脚本启动 ==="
echo "环境: $ENV"
echo "区域: $REGION"

check_dependencies() {
    echo "检查依赖..."
    
    if ! command -v aws &> /dev/null; then
        echo "错误: AWS CLI 未安装"
        exit 1
    fi
    
    if ! command -v docker &> /dev/null; then
        echo "错误: Docker 未安装"
        exit 1
    fi
    
    if ! command -v terraform &> /dev/null; then
        echo "错误: Terraform 未安装"
        exit 1
    fi
    
    echo "依赖检查完成"
}

configure_aws() {
    echo "配置 AWS..."
    
    if ! aws sts get-caller-identity &> /dev/null; then
        echo "错误: AWS 认证失败，请运行 aws configure"
        exit 1
    fi
    
    echo "AWS 配置完成"
}

build_and_push_image() {
    echo "构建并推送 Docker 镜像..."
    
    cd "$PROJECT_ROOT"
    
    ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
    ECR_REPOSITORY="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com/${PROJECT_NAME}-api-${ENV}"
    
    aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com"
    
    docker build -t "${PROJECT_NAME}-api" .
    docker tag "${PROJECT_NAME}-api:latest" "${ECR_REPOSITORY}:latest"
    docker tag "${PROJECT_NAME}-api:latest" "${ECR_REPOSITORY}:$(git rev-parse --short HEAD)"
    docker push "${ECR_REPOSITORY}:latest"
    docker push "${ECR_REPOSITORY}:$(git rev-parse --short HEAD)"
    
    echo "Docker 镜像推送完成"
}

deploy_infrastructure() {
    echo "部署基础设施 (Terraform)..."
    
    cd "$PROJECT_ROOT/terraform"
    
    terraform init -input=false
    terraform workspace select "$ENV" || terraform workspace new "$ENV"
    terraform apply -var "environment=$ENV" -var "aws_region=$REGION" -auto-approve
    
    echo "基础设施部署完成"
}

deploy_service() {
    echo "部署 ECS 服务..."
    
    cd "$PROJECT_ROOT"
    
    CLUSTER_NAME="${PROJECT_NAME}-cluster-${ENV}"
    SERVICE_NAME="${PROJECT_NAME}-api-service-${ENV}"
    
    aws ecs update-service \
        --cluster "$CLUSTER_NAME" \
        --service "$SERVICE_NAME" \
        --force-new-deployment \
        --region "$REGION"
    
    echo "ECS 服务部署完成"
}

main() {
    check_dependencies
    configure_aws
    build_and_push_image
    deploy_infrastructure
    deploy_service
    
    echo ""
    echo "=== 部署完成 ==="
    echo "API 端点: $(cd "$PROJECT_ROOT/terraform" && terraform output -raw api_endpoint)"
    echo "查看日志: aws logs tail --follow --region $REGION /ecs/${PROJECT_NAME}-api-${ENV}"
}

main "$@"
