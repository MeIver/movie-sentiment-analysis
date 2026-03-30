#!/bin/bash
# 本地开发环境启动脚本

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

echo "=== 本地开发环境启动 ==="

cd "$PROJECT_ROOT"

case "${1:-start}" in
    start)
        echo "启动开发环境 (API + Jupyter)..."
        docker-compose up -d dev api
        echo ""
        echo "服务已启动:"
        echo "API: http://localhost:8000"
        echo "API Docs: http://localhost:8000/docs"
        echo "Jupyter: http://localhost:8888?token=dev123"
        ;;
    
    stop)
        echo "停止开发环境..."
        docker-compose down
        ;;
    
    train)
        echo "启动模型训练..."
        docker-compose run --rm dev python src/train.py --download
        ;;
        
    shell)
        echo "进入开发容器 shell..."
        docker-compose run --rm dev bash
        ;;
        
    logs)
        echo "查看日志..."
        docker-compose logs -f
        ;;
        
    clean)
        echo "清理开发环境..."
        docker-compose down -v --rmi local
        ;;
        
    *)
        echo "用法: $0 {start|stop|train|shell|logs|clean}"
        exit 1
        ;;
esac
