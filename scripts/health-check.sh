#!/bin/bash
# 健康检查脚本

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

ENDPOINT="${1:-http://localhost:8000}"
TIMEOUT=30

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }

# 检查端点
check_endpoint() {
    local url="$1"
    local description="$2"
    
    log_info "检查 $description..."
    
    response=$(curl -s -o /dev/null -w "%{http_code}" "$url" --max-time "$TIMEOUT" || echo "000")
    
    if [ "$response" = "200" ]; then
        log_info "✓ $description 正常"
        return 0
    else
        log_error "✗ $description 异常 (HTTP $response)"
        return 1
    fi
}

# 检查健康状态
check_health() {
    log_info "检查应用健康状态..."
    
    health_response=$(curl -s "$ENDPOINT/health" --max-time "$TIMEOUT" || echo '{"status": "error"}')
    
    if echo "$health_response" | grep -q '"status":"healthy"'; then
        log_info "✓ 应用健康状态正常"
        echo "$health_response" | python3 -m json.tool 2>/dev/null || echo "$health_response"
        return 0
    else
        log_error "✗ 应用健康状态异常"
        echo "$health_response"
        return 1
    fi
}

# 检查模型状态
check_model() {
    log_info "检查模型状态..."
    
    model_response=$(curl -s "$ENDPOINT/model/info" --max-time "$TIMEOUT" || echo '{}')
    
    if echo "$model_response" | grep -q '"loaded":true'; then
        log_info "✓ 模型已加载"
        echo "$model_response" | python3 -m json.tool 2>/dev/null || echo "$model_response"
        return 0
    else
        log_warning "⚠ 模型可能未加载"
        echo "$model_response"
        return 1
    fi
}

# 测试预测API
test_prediction() {
    log_info "测试预测API..."
    
    test_response=$(curl -s -X POST "$ENDPOINT/predict" \
        -H "Content-Type: application/json" \
        -d '{"text": "This movie is absolutely fantastic!"}' \
        --max-time "$TIMEOUT" || echo '{}')
    
    if echo "$test_response" | grep -q '"sentiment"'; then
        log_info "✓ 预测API正常"
        echo "$test_response" | python3 -m json.tool 2>/dev/null || echo "$test_response"
        return 0
    else
        log_error "✗ 预测API异常"
        echo "$test_response"
        return 1
    fi
}

# 主检查流程
main() {
    echo "========================================"
    echo "  健康检查 - $ENDPOINT"
    echo "========================================"
    echo ""
    
    local exit_code=0
    
    # 基础连通性检查
    if ! check_endpoint "$ENDPOINT" "基础连通性"; then
        exit 1
    fi
    
    # 健康检查
    if ! check_health; then
        exit_code=1
    fi
    
    # 模型检查
    if ! check_model; then
        exit_code=1
    fi
    
    # 预测测试
    if ! test_prediction; then
        exit_code=1
    fi
    
    echo ""
    echo "========================================"
    if [ $exit_code -eq 0 ]; then
        log_info "所有检查通过!"
    else
        log_error "部分检查失败，请查看上方详情"
    fi
    echo "========================================"
    
    exit $exit_code
}

main
