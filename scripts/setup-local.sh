#!/bin/bash
# 本地开发环境设置脚本

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# 检查Docker是否运行
check_docker() {
    log_info "检查Docker状态..."
    if ! docker info &> /dev/null; then
        log_error "Docker未运行，请先启动Docker"
        exit 1
    fi
    log_success "Docker运行正常"
}

# 创建必要的目录
setup_directories() {
    log_info "创建必要的目录..."
    mkdir -p data models logs reports tests
    log_success "目录创建完成"
}

# 创建虚拟环境
setup_venv() {
    log_info "设置Python虚拟环境..."
    
    if [ ! -d "venv" ]; then
        python3 -m venv venv
        log_success "虚拟环境创建完成"
    else
        log_warning "虚拟环境已存在"
    fi
    
    source venv/bin/activate
    
    log_info "安装依赖..."
    pip install --upgrade pip
    pip install -r requirements.txt
    pip install -r requirements-dev.txt
    
    log_success "依赖安装完成"
}

# 设置pre-commit钩子
setup_precommit() {
    log_info "设置pre-commit钩子..."
    
    if command -v pre-commit &> /dev/null; then
        pre-commit install
        log_success "pre-commit钩子安装完成"
    else
        log_warning "pre-commit未安装，跳过"
    fi
}

# 启动本地开发环境
start_dev_environment() {
    log_info "启动本地开发环境..."
    
    docker-compose -f docker-compose.dev.yml up -d
    
    log_success "开发环境已启动"
    echo ""
    echo "服务地址:"
    echo "  - Jupyter Lab: http://localhost:8888"
    echo "  - API (Dev):   http://localhost:8000"
    echo "  - MinIO:       http://localhost:9001 (minioadmin/minioadmin123)"
    echo ""
    echo "查看日志: docker-compose -f docker-compose.dev.yml logs -f"
    echo "停止环境: docker-compose -f docker-compose.dev.yml down"
}

# 运行测试
run_tests() {
    log_info "运行测试..."
    
    source venv/bin/activate
    
    # 代码格式检查
    log_info "运行Black格式检查..."
    black --check src/ inference/ || true
    
    # 代码风格检查
    log_info "运行Flake8检查..."
    flake8 src/ inference/ --max-line-length=100 || true
    
    # 类型检查
    log_info "运行MyPy类型检查..."
    mypy src/ inference/ --ignore-missing-imports || true
    
    # 单元测试
    log_info "运行单元测试..."
    pytest tests/ -v --cov=src --cov=inference --cov-report=html || true
    
    log_success "测试完成"
}

# 主菜单
show_menu() {
    echo ""
    echo "========================================"
    echo "  电影情感分析项目 - 本地开发设置"
    echo "========================================"
    echo ""
    echo "请选择操作:"
    echo "  1) 完整设置 (推荐)"
    echo "  2) 仅设置目录结构"
    echo "  3) 仅设置Python环境"
    echo "  4) 启动开发环境 (Docker)"
    echo "  5) 运行测试"
    echo "  6) 退出"
    echo ""
}

# 完整设置
full_setup() {
    check_docker
    setup_directories
    setup_venv
    setup_precommit
    start_dev_environment
    
    echo ""
    log_success "完整设置完成!"
    echo ""
    echo "下一步:"
    echo "  1. 激活虚拟环境: source venv/bin/activate"
    echo "  2. 访问Jupyter Lab: http://localhost:8888"
    echo "  3. 开始开发!"
}

# 主函数
main() {
    if [ $# -eq 0 ]; then
        show_menu
        read -p "请输入选项 (1-6): " choice
    else
        choice=$1
    fi
    
    case $choice in
        1)
            full_setup
            ;;
        2)
            setup_directories
            ;;
        3)
            setup_venv
            setup_precommit
            ;;
        4)
            check_docker
            start_dev_environment
            ;;
        5)
            run_tests
            ;;
        6)
            exit 0
            ;;
        *)
            log_error "无效选项"
            exit 1
            ;;
    esac
}

main "$@"
