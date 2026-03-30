#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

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

check_prerequisites() {
    log_info "Checking prerequisites..."
    
    local missing_tools=()
    
    command -v docker >/dev/null 2>&1 || missing_tools+=("docker")
    command -v docker-compose >/dev/null 2>&1 || missing_tools+=("docker-compose")
    command -v python3 >/dev/null 2>&1 || missing_tools+=("python3")
    command -v git >/dev/null 2>&1 || missing_tools+=("git")
    
    if [ ${#missing_tools[@]} -ne 0 ]; then
        log_error "Missing required tools: ${missing_tools[*]}"
        exit 1
    fi
    
    log_success "All prerequisites satisfied"
}

build_image() {
    local environment="${1:-dev}"
    local image_name="${IMAGE_NAME:-movie-sentiment-analysis}"
    local image_tag="${IMAGE_TAG:-latest}"
    
    log_info "Building Docker image for ${environment} environment..."
    
    cd "${PROJECT_ROOT}"
    
    if [ "${environment}" = "prod" ]; then
        docker build \
            --build-arg BUILD_DATE="$(date -u +'%Y-%m-%dT%H:%M:%SZ')" \
            --build-arg VERSION="${image_tag}" \
            -t "${image_name}:${image_tag}" \
            -f Dockerfile \
            .
    else
        docker build \
            -t "${image_name}:${image_tag}" \
            -f Dockerfile.dev \
            .
    fi
    
    log_success "Image built successfully: ${image_name}:${image_tag}"
}

push_image() {
    local registry="${1:-ghcr.io}"
    local image_name="${IMAGE_NAME:-movie-sentiment-analysis}"
    local image_tag="${IMAGE_TAG:-latest}"
    
    log_info "Pushing image to ${registry}..."
    
    docker tag "${image_name}:${image_tag}" "${registry}/${image_name}:${image_tag}"
    docker push "${registry}/${image_name}:${image_tag}"
    
    log_success "Image pushed successfully"
}

deploy_local() {
    log_info "Deploying to local environment..."
    
    cd "${PROJECT_ROOT}"
    
    docker-compose up -d --build
    
    log_success "Local deployment complete"
    log_info "Jupyter Notebook: http://localhost:8888"
    log_info "MLflow UI: http://localhost:5000"
}

deploy_staging() {
    log_info "Deploying to staging environment..."
    
    local image_name="${IMAGE_NAME:-movie-sentiment-analysis}"
    local registry="${DOCKER_REGISTRY:-ghcr.io}"
    
    build_image "prod"
    push_image "${registry}"
    
    cd "${PROJECT_ROOT}"
    
    export DOCKER_REGISTRY="${registry}"
    export IMAGE_NAME="${image_name}"
    export IMAGE_TAG="${IMAGE_TAG:-latest}"
    
    docker-compose -f docker-compose.prod.yml -p sentiment-staging up -d
    
    log_success "Staging deployment complete"
}

deploy_production() {
    log_info "Deploying to production environment..."
    
    local image_name="${IMAGE_NAME:-movie-sentiment-analysis}"
    local registry="${DOCKER_REGISTRY:-ghcr.io}"
    
    build_image "prod"
    push_image "${registry}"
    
    log_warning "Production deployment requires manual approval"
    read -p "Continue with production deployment? (y/N) " -n 1 -r
    echo
    
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        log_warning "Production deployment cancelled"
        exit 0
    fi
    
    cd "${PROJECT_ROOT}"
    
    export DOCKER_REGISTRY="${registry}"
    export IMAGE_NAME="${image_name}"
    export IMAGE_TAG="${IMAGE_TAG:-latest}"
    export LOG_LEVEL="WARNING"
    
    docker-compose -f docker-compose.prod.yml -p sentiment-production up -d
    
    log_success "Production deployment complete"
}

run_training() {
    log_info "Running model training..."
    
    cd "${PROJECT_ROOT}"
    
    if [ ! -d "data" ]; then
        log_error "Data directory not found. Please ensure data is available."
        exit 1
    fi
    
    docker-compose run --rm training
    
    log_success "Training complete"
}

stop_services() {
    log_info "Stopping all services..."
    
    cd "${PROJECT_ROOT}"
    
    docker-compose down
    docker-compose -f docker-compose.prod.yml down 2>/dev/null || true
    
    log_success "All services stopped"
}

show_logs() {
    local service="${1:-}"
    
    cd "${PROJECT_ROOT}"
    
    if [ -n "${service}" ]; then
        docker-compose logs -f "${service}"
    else
        docker-compose logs -f
    fi
}

cleanup() {
    log_info "Cleaning up Docker resources..."
    
    docker system prune -f
    docker volume prune -f
    
    log_success "Cleanup complete"
}

show_help() {
    cat << EOF
Usage: $(basename "$0") <command> [options]

Commands:
    build [env]         Build Docker image (env: dev|prod, default: dev)
    push [registry]     Push image to registry (default: ghcr.io)
    deploy-local        Deploy to local environment
    deploy-staging      Deploy to staging environment
    deploy-production    Deploy to production environment
    train               Run model training
    stop                Stop all running services
    logs [service]      Show logs (optional: specify service name)
    cleanup             Clean up Docker resources
    help                Show this help message

Environment Variables:
    IMAGE_NAME          Docker image name (default: movie-sentiment-analysis)
    IMAGE_TAG           Docker image tag (default: latest)
    DOCKER_REGISTRY     Docker registry URL (default: ghcr.io)

Examples:
    $(basename "$0") build prod
    $(basename "$0") deploy-local
    $(basename "$0") deploy-staging
    $(basename "$0") train
    $(basename "$0") logs training
EOF
}

main() {
    local command="${1:-help}"
    
    case "${command}" in
        build)
            check_prerequisites
            build_image "${2:-dev}"
            ;;
        push)
            push_image "${2:-ghcr.io}"
            ;;
        deploy-local)
            check_prerequisites
            deploy_local
            ;;
        deploy-staging)
            check_prerequisites
            deploy_staging
            ;;
        deploy-production)
            check_prerequisites
            deploy_production
            ;;
        train)
            check_prerequisites
            run_training
            ;;
        stop)
            stop_services
            ;;
        logs)
            show_logs "${2:-}"
            ;;
        cleanup)
            cleanup
            ;;
        help|--help|-h)
            show_help
            ;;
        *)
            log_error "Unknown command: ${command}"
            show_help
            exit 1
            ;;
    esac
}

main "$@"
