#!/bin/bash
# 部署测试脚本 - Bash版本
# 用于测试部署是否成功

set -euo pipefail

# 默认配置
ENDPOINT="${1:-http://localhost:8000}"
TIMEOUT=30

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# 日志函数
log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[PASS]${NC} $1"; }
log_error() { echo -e "${RED}[FAIL]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARN]${NC} $1"; }

# 计数器
PASS_COUNT=0
FAIL_COUNT=0

# 测试函数
run_test() {
    local name="$1"
    local command="$2"
    local expected="${3:-}"
    
    log_info "测试: $name"
    
    if response=$(eval "$command" 2>&1); then
        if [[ -n "$expected" ]]; then
            if echo "$response" | grep -q "$expected"; then
                log_success "$name"
                ((PASS_COUNT++))
                return 0
            else
                log_error "$name - 未找到期望内容: $expected"
                ((FAIL_COUNT++))
                return 1
            fi
        else
            log_success "$name"
            ((PASS_COUNT++))
            return 0
        fi
    else
        log_error "$name - $response"
        ((FAIL_COUNT++))
        return 1
    fi
}

# 测试1: 健康检查端点
test_health() {
    run_test "Health Endpoint" \
        "curl -s -f --max-time $TIMEOUT $ENDPOINT/health" \
        '"status":"healthy"'
}

# 测试2: 根路径
test_root() {
    run_test "Root Endpoint" \
        "curl -s -f --max-time $TIMEOUT $ENDPOINT" \
        '"service"'
}

# 测试3: 模型信息端点
test_model_info() {
    run_test "Model Info" \
        "curl -s -f --max-time $TIMEOUT $ENDPOINT/model/info" \
        '"loaded":true'
}

# 测试4: 预测端点 - 正面情感
test_predict_positive() {
    local response
    response=$(curl -s -f --max-time $TIMEOUT \
        -X POST "$ENDPOINT/predict" \
        -H "Content-Type: application/json" \
        -d '{"text": "This movie is absolutely fantastic! I loved it."}' 2>&1)
    
    if echo "$response" | grep -q '"sentiment":"positive"'; then
        log_success "Predict Positive"
        ((PASS_COUNT++))
    else
        log_error "Predict Positive - Response: $response"
        ((FAIL_COUNT++))
    fi
}

# 测试5: 预测端点 - 负面情感
test_predict_negative() {
    local response
    response=$(curl -s -f --max-time $TIMEOUT \
        -X POST "$ENDPOINT/predict" \
        -H "Content-Type: application/json" \
        -d '{"text": "This movie was terrible. Complete waste of time."}' 2>&1)
    
    if echo "$response" | grep -q '"sentiment":"negative"'; then
        log_success "Predict Negative"
        ((PASS_COUNT++))
    else
        log_error "Predict Negative - Response: $response"
        ((FAIL_COUNT++))
    fi
}

# 测试6: 批量预测
test_predict_batch() {
    local response
    response=$(curl -s -f --max-time $TIMEOUT \
        -X POST "$ENDPOINT/predict/batch" \
        -H "Content-Type: application/json" \
        -d '["Great movie!", "Terrible film.", "It was okay."]' 2>&1)
    
    if echo "$response" | grep -q '"count":3'; then
        log_success "Predict Batch"
        ((PASS_COUNT++))
    else
        log_error "Predict Batch - Response: $response"
        ((FAIL_COUNT++))
    fi
}

# 测试7: 错误处理
test_error_handling() {
    log_info "测试: Error Handling"
    
    local status
    status=$(curl -s -o /dev/null -w "%{http_code}" --max-time $TIMEOUT \
        -X POST "$ENDPOINT/predict" \
        -H "Content-Type: application/json" \
        -d '{"text": ""}' 2>&1)
    
    if [[ "$status" == "422" ]]; then
        log_success "Error Handling (422 for empty text)"
        ((PASS_COUNT++))
    else
        log_error "Error Handling - Expected 422, got $status"
        ((FAIL_COUNT++))
    fi
}

# 测试8: 性能测试
test_performance() {
    log_info "测试: Performance"
    
    local total_time=0
    local count=5
    
    for i in $(seq 1 $count); do
        local start end duration
        start=$(date +%s%N)
        
        curl -s -o /dev/null --max-time $TIMEOUT \
            -X POST "$ENDPOINT/predict" \
            -H "Content-Type: application/json" \
            -d '{"text": "Performance test review."}' 2>&1 || true
        
        end=$(date +%s%N)
        duration=$(( (end - start) / 1000000 ))  # 转换为毫秒
        total_time=$((total_time + duration))
    done
    
    local avg_time=$((total_time / count))
    
    if [[ $avg_time -lt 1000 ]]; then
        log_success "Performance (Avg: ${avg_time}ms)"
        ((PASS_COUNT++))
    else
        log_warning "Performance (Slow: ${avg_time}ms)"
        ((PASS_COUNT++))  # 仍然算通过，只是警告
    fi
}

# 测试9: 指标端点
test_metrics() {
    run_test "Metrics Endpoint" \
        "curl -s -f --max-time $TIMEOUT $ENDPOINT/metrics" \
        "prometheus"
}

# 测试10: API文档
test_docs() {
    log_info "测试: API Docs"
    
    local status
    status=$(curl -s -o /dev/null -w "%{http_code}" --max-time $TIMEOUT "$ENDPOINT/docs" 2>&1)
    
    if [[ "$status" == "200" ]]; then
        log_success "API Docs (Swagger UI)"
        ((PASS_COUNT++))
    else
        log_error "API Docs - Status: $status"
        ((FAIL_COUNT++))
    fi
}

# 主函数
main() {
    echo "========================================"
    echo "  部署测试工具"
    echo "  Endpoint: $ENDPOINT"
    echo "========================================"
    echo ""
    
    # 检查curl是否安装
    if ! command -v curl &> /dev/null; then
        log_error "curl 未安装"
        exit 1
    fi
    
    # 等待服务就绪
    log_info "等待服务就绪..."
    local retries=0
    local max_retries=10
    
    while [[ $retries -lt $max_retries ]]; do
        if curl -s -f --max-time 5 "$ENDPOINT/health" &> /dev/null; then
            log_success "服务已就绪"
            break
        fi
        ((retries++))
        log_info "等待中... ($retries/$max_retries)"
        sleep 2
    done
    
    if [[ $retries -eq $max_retries ]]; then
        log_error "服务未就绪"
        exit 1
    fi
    
    echo ""
    
    # 执行所有测试
    test_health
    test_root
    test_model_info
    test_predict_positive
    test_predict_negative
    test_predict_batch
    test_error_handling
    test_performance
    test_metrics
    test_docs
    
    # 输出总结
    echo ""
    echo "========================================"
    echo "  测试结果总结"
    echo "========================================"
    echo ""
    echo "通过: $PASS_COUNT"
    echo "失败: $FAIL_COUNT"
    echo "总计: $((PASS_COUNT + FAIL_COUNT))"
    echo ""
    
    if [[ $FAIL_COUNT -eq 0 ]]; then
        echo -e "${GREEN}✓ 所有测试通过!${NC}"
        exit 0
    else
        echo -e "${RED}✗ 部分测试失败${NC}"
        exit 1
    fi
}

# 执行主函数
main "$@"
