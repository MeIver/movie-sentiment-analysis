#!/bin/bash
# 部署脚本 - 用于自动化部署流程

set -euo pipefail

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 日志函数
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# 显示帮助信息
show_help() {
    cat << EOF
Usage: $0 [OPTIONS] COMMAND

部署脚本 - 用于电影情感分析项目的自动化部署

Commands:
    build           构建Docker镜像
    push            推送镜像到仓库
    deploy          部署到指定环境
    destroy         销毁基础设施
    status          查看部署状态
    logs            查看日志
    rollback        回滚到上一个版本

Options:
    -e, --env       指定环境 (dev, staging, prod) [默认: dev]
    -t, --tag       指定镜像标签 [默认: latest]
    -r, --region    指定AWS区域 [默认: us-east-1]
    -h, --help      显示帮助信息

Examples:
    $0 build -e dev -t v1.0.0
    $0 deploy -e prod
    $0 status -e staging
    $0 logs -e prod
    $0 rollback -e prod
EOF
}

# 参数解析
ENVIRONMENT="dev"
TAG="latest"
REGION="us-east-1"
COMMAND=""

while [[ $# -gt 0 ]]; do
    case $1 in
        -e|--env)
            ENVIRONMENT="$2"
            shift 2
            ;;
        -t|--tag)
            TAG="$2"
            shift 2
            ;;
        -r|--region)
            REGION="$2"
            shift 2
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        build|push|deploy|destroy|status|logs|rollback)
            COMMAND="$1"
            shift
            ;;
        *)
            log_error "未知参数: $1"
            show_help
            exit 1
            ;;
    esac
done

# 验证环境
validate_environment() {
    if [[ ! "$ENVIRONMENT" =~ ^(dev|staging|prod)$ ]]; then
        log_error "无效的环境: $ENVIRONMENT"
        exit 1
    fi
}

# 检查依赖
check_dependencies() {
    local deps=("docker" "aws" "terraform")
    for dep in "${deps[@]}"; do
        if ! command -v "$dep" &> /dev/null; then
            log_error "未找到依赖: $dep"
            exit 1
        fi
    done
    log_success "所有依赖已安装"
}

# 配置AWS
configure_aws() {
    export AWS_REGION="$REGION"
    log_info "配置AWS区域: $REGION"
    
    # 验证AWS凭证
    if ! aws sts get-caller-identity &> /dev/null; then
        log_error "AWS凭证无效或未配置"
        exit 1
    fi
    log_success "AWS凭证验证通过"
}

# 构建Docker镜像
build_image() {
    log_info "开始构建Docker镜像..."
    
    local image_name="sentiment-analysis"
    local full_tag="${image_name}:${TAG}"
    
    # 构建生产镜像
    docker build \
        --target production \
        -t "$full_tag" \
        -t "${image_name}:latest" \
        --build-arg BUILD_DATE="$(date -u +'%Y-%m-%dT%H:%M:%SZ')" \
        --build-arg VERSION="$TAG" \
        .
    
    if [ $? -eq 0 ]; then
        log_success "镜像构建成功: $full_tag"
    else
        log_error "镜像构建失败"
        exit 1
    fi
}

# 推送镜像到ECR
push_image() {
    log_info "开始推送镜像到ECR..."
    
    local account_id=$(aws sts get-caller-identity --query Account --output text)
    local ecr_repo="${account_id}.dkr.ecr.${REGION}.amazonaws.com/sentiment-analysis"
    
    # 登录ECR
    aws ecr get-login-password --region "$REGION" | \
        docker login --username AWS --password-stdin "$ecr_repo"
    
    # 标记镜像
    docker tag "sentiment-analysis:${TAG}" "${ecr_repo}:${TAG}"
    docker tag "sentiment-analysis:${TAG}" "${ecr_repo}:latest"
    
    # 推送镜像
    docker push "${ecr_repo}:${TAG}"
    docker push "${ecr_repo}:latest"
    
    log_success "镜像推送成功: ${ecr_repo}:${TAG}"
}

# 部署基础设施
deploy_infrastructure() {
    log_info "开始部署基础设施到 $ENVIRONMENT 环境..."
    
    cd infrastructure/terraform
    
    # 初始化Terraform
    log_info "初始化Terraform..."
    terraform init -backend-config="key=${ENVIRONMENT}/terraform.tfstate"
    
    # 选择工作区
    terraform workspace select "$ENVIRONMENT" 2>/dev/null || terraform workspace new "$ENVIRONMENT"
    
    # 计划变更
    log_info "生成执行计划..."
    terraform plan \
        -var="environment=${ENVIRONMENT}" \
        -var="container_image=${ECR_REPO}:${TAG}" \
        -out=tfplan
    
    # 应用变更
    log_info "应用变更..."
    terraform apply tfplan
    
    cd ../..
    
    log_success "基础设施部署完成"
}

# 销毁基础设施
destroy_infrastructure() {
    log_warning "即将销毁 $ENVIRONMENT 环境的基础设施!"
    read -p "确定要继续吗? (yes/no): " confirm
    
    if [[ "$confirm" != "yes" ]]; then
        log_info "操作已取消"
        exit 0
    fi
    
    cd infrastructure/terraform
    
    terraform workspace select "$ENVIRONMENT"
    terraform destroy \
        -var="environment=${ENVIRONMENT}" \
        -auto-approve
    
    cd ../..
    
    log_success "基础设施已销毁"
}

# 查看部署状态
show_status() {
    log_info "查看 $ENVIRONMENT 环境状态..."
    
    cd infrastructure/terraform
    terraform workspace select "$ENVIRONMENT"
    
    echo ""
    echo "=== Terraform 输出 ==="
    terraform output
    
    echo ""
    echo "=== ECS 服务状态 ==="
    local cluster_name="sentiment-analysis-${ENVIRONMENT}-cluster"
    local service_name="sentiment-analysis-${ENVIRONMENT}-service"
    
    aws ecs describe-services \
        --cluster "$cluster_name" \
        --services "$service_name" \
        --query 'services[0].{Name:serviceName,Status:status,Running:runningCount,Desired:desiredCount,Pending:pendingCount}'
    
    cd ../..
}

# 查看日志
show_logs() {
    log_info "查看 $ENVIRONMENT 环境日志..."
    
    local log_group="/ecs/sentiment-analysis-${ENVIRONMENT}"
    
    aws logs tail "$log_group" --follow
}

# 回滚部署
rollback() {
    log_warning "开始回滚 $ENVIRONMENT 环境..."
    
    local cluster_name="sentiment-analysis-${ENVIRONMENT}-cluster"
    local service_name="sentiment-analysis-${ENVIRONMENT}-service"
    
    # 获取上一个任务定义
    local previous_task_def=$(aws ecs describe-services \
        --cluster "$cluster_name" \
        --services "$service_name" \
        --query 'services[0].deployments[0].taskDefinition' \
        --output text)
    
    # 部署上一个版本
    aws ecs update-service \
        --cluster "$cluster_name" \
        --service "$service_name" \
        --task-definition "$previous_task_def" \
        --force-new-deployment
    
    log_success "回滚完成"
}

# 主函数
main() {
    validate_environment
    
    case "$COMMAND" in
        build)
            check_dependencies
            build_image
            ;;
        push)
            check_dependencies
            configure_aws
            push_image
            ;;
        deploy)
            check_dependencies
            configure_aws
            build_image
            push_image
            deploy_infrastructure
            ;;
        destroy)
            check_dependencies
            configure_aws
            destroy_infrastructure
            ;;
        status)
            check_dependencies
            configure_aws
            show_status
            ;;
        logs)
            check_dependencies
            configure_aws
            show_logs
            ;;
        rollback)
            check_dependencies
            configure_aws
            rollback
            ;;
        *)
            log_error "未知命令: $COMMAND"
            show_help
            exit 1
            ;;
    esac
}

main
