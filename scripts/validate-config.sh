#!/bin/bash
# 配置验证脚本 - Bash版本
# 用于验证所有配置文件的正确性

set -euo pipefail

# 颜色定义
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 日志函数
log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[PASS]${NC} $1"; }
log_error() { echo -e "${RED}[FAIL]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARN]${NC} $1"; }

# 计数器
PASS_COUNT=0
FAIL_COUNT=0
WARN_COUNT=0

# 检查命令是否存在
check_command() {
    if command -v "$1" &> /dev/null; then
        return 0
    else
        return 1
    fi
}

# 运行测试并记录结果
run_test() {
    local name="$1"
    local command="$2"
    
    log_info "测试: $name"
    if eval "$command" &> /dev/null; then
        log_success "$name"
        ((PASS_COUNT++))
        return 0
    else
        log_error "$name"
        ((FAIL_COUNT++))
        return 1
    fi
}

# 1. 验证Docker配置
validate_docker() {
    log_info "===== 验证 Docker 配置 ====="
    
    # 检查Dockerfile
    if [[ -f "Dockerfile" ]]; then
        # 检查多阶段构建
        if grep -q "FROM.*as" Dockerfile; then
            log_success "Dockerfile 使用多阶段构建"
            ((PASS_COUNT++))
        else
            log_warning "Dockerfile 建议使用多阶段构建"
            ((WARN_COUNT++))
        fi
        
        # 检查非root用户
        if grep -q "USER" Dockerfile; then
            log_success "Dockerfile 设置了非root用户"
            ((PASS_COUNT++))
        else
            log_warning "Dockerfile 建议设置非root用户"
            ((WARN_COUNT++))
        fi
        
        # 检查健康检查
        if grep -q "HEALTHCHECK" Dockerfile; then
            log_success "Dockerfile 包含健康检查"
            ((PASS_COUNT++))
        else
            log_warning "Dockerfile 建议添加健康检查"
            ((WARN_COUNT++))
        fi
        
        # 语法检查（如果docker可用）
        if check_command docker; then
            if docker build --target production -t test-build:latest . &> /dev/null; then
                log_success "Dockerfile 语法正确"
                ((PASS_COUNT++))
            else
                log_error "Dockerfile 语法错误"
                ((FAIL_COUNT++))
            fi
            # 清理测试镜像
            docker rmi test-build:latest &> /dev/null || true
        fi
    else
        log_error "Dockerfile 不存在"
        ((FAIL_COUNT++))
    fi
    
    # 检查docker-compose.yml
    if [[ -f "docker-compose.yml" ]]; then
        if check_command docker-compose; then
            if docker-compose config &> /dev/null; then
                log_success "docker-compose.yml 语法正确"
                ((PASS_COUNT++))
            else
                log_error "docker-compose.yml 语法错误"
                ((FAIL_COUNT++))
            fi
        else
            log_warning "docker-compose 未安装，跳过语法检查"
            ((WARN_COUNT++))
        fi
    else
        log_warning "docker-compose.yml 不存在"
        ((WARN_COUNT++))
    fi
}

# 2. 验证Terraform配置
validate_terraform() {
    log_info "===== 验证 Terraform 配置 ====="
    
    local tf_path="infrastructure/terraform"
    
    if [[ -d "$tf_path" ]]; then
        if check_command terraform; then
            cd "$tf_path"
            
            # 格式化检查
            if terraform fmt -check -recursive; then
                log_success "Terraform 文件格式正确"
                ((PASS_COUNT++))
            else
                log_warning "Terraform 文件需要格式化 (运行: terraform fmt -recursive)"
                ((WARN_COUNT++))
            fi
            
            # 初始化（仅验证，不创建资源）
            if terraform init -backend=false &> /dev/null; then
                log_success "Terraform 初始化成功"
                ((PASS_COUNT++))
            else
                log_error "Terraform 初始化失败"
                ((FAIL_COUNT++))
            fi
            
            # 验证
            if terraform validate; then
                log_success "Terraform 配置验证通过"
                ((PASS_COUNT++))
            else
                log_error "Terraform 配置验证失败"
                ((FAIL_COUNT++))
            fi
            
            cd - > /dev/null
        else
            log_warning "Terraform 未安装，跳过验证"
            ((WARN_COUNT++))
        fi
        
        # 检查必要文件
        local required_files=("main.tf" "variables.tf")
        for file in "${required_files[@]}"; do
            if [[ -f "$tf_path/$file" ]]; then
                log_success "找到必要文件: $file"
                ((PASS_COUNT++))
            else
                log_warning "缺少文件: $file"
                ((WARN_COUNT++))
            fi
        done
    else
        log_warning "Terraform 配置目录不存在"
        ((WARN_COUNT++))
    fi
}

# 3. 验证GitHub Actions配置
validate_github_actions() {
    log_info "===== 验证 GitHub Actions 配置 ====="
    
    local workflows_path=".github/workflows"
    
    if [[ -d "$workflows_path" ]]; then
        local has_error=false
        
        for file in "$workflows_path"/*.yml; do
            if [[ -f "$file" ]]; then
                local filename=$(basename "$file")
                
                # 检查必要的字段
                if grep -q "^name:" "$file" && \
                   grep -q "^on:" "$file" && \
                   grep -q "^jobs:" "$file"; then
                    log_success "$filename 格式正确"
                    ((PASS_COUNT++))
                else
                    log_error "$filename 缺少必要字段"
                    ((FAIL_COUNT++))
                    has_error=true
                fi
                
                # YAML语法检查
                if check_command python3; then
                    if python3 -c "import yaml; yaml.safe_load(open('$file'))" 2>/dev/null; then
                        log_success "$filename YAML语法正确"
                        ((PASS_COUNT++))
                    else
                        log_error "$filename YAML语法错误"
                        ((FAIL_COUNT++))
                        has_error=true
                    fi
                fi
            fi
        done
        
        if [[ "$has_error" == false ]]; then
            log_success "所有工作流文件格式正确"
        fi
    else
        log_warning "GitHub Actions 工作流目录不存在"
        ((WARN_COUNT++))
    fi
}

# 4. 验证监控配置
validate_monitoring() {
    log_info "===== 验证监控配置 ====="
    
    local monitoring_path="monitoring"
    
    if [[ -d "$monitoring_path" ]]; then
        # 检查Prometheus配置
        if [[ -f "$monitoring_path/prometheus.yml" ]]; then
            if grep -q "scrape_configs:" "$monitoring_path/prometheus.yml"; then
                log_success "Prometheus 配置格式正确"
                ((PASS_COUNT++))
            else
                log_warning "Prometheus 配置可能缺少 scrape_configs"
                ((WARN_COUNT++))
            fi
            
            # YAML语法检查
            if check_command python3; then
                if python3 -c "import yaml; yaml.safe_load(open('$monitoring_path/prometheus.yml'))" 2>/dev/null; then
                    log_success "Prometheus YAML语法正确"
                    ((PASS_COUNT++))
                else
                    log_error "Prometheus YAML语法错误"
                    ((FAIL_COUNT++))
                fi
            fi
        else
            log_warning "Prometheus 配置文件不存在"
            ((WARN_COUNT++))
        fi
        
        # 检查告警规则
        if [[ -f "$monitoring_path/alert_rules.yml" ]]; then
            log_success "找到告警规则文件"
            ((PASS_COUNT++))
        else
            log_warning "告警规则文件不存在"
            ((WARN_COUNT++))
        fi
    else
        log_warning "监控配置目录不存在"
        ((WARN_COUNT++))
    fi
}

# 5. 验证Python依赖
validate_python_deps() {
    log_info "===== 验证 Python 依赖 ====="
    
    local req_files=("requirements.txt" "requirements-dev.txt")
    
    for file in "${req_files[@]}"; do
        if [[ -f "$file" ]]; then
            local package_count=$(grep -c "^[a-zA-Z]" "$file" 2>/dev/null || echo "0")
            log_success "$file 包含 $package_count 个包"
            ((PASS_COUNT++))
            
            # 检查是否有重复的包
            local duplicates=$(grep "^[a-zA-Z]" "$file" | sort | uniq -d)
            if [[ -z "$duplicates" ]]; then
                log_success "$file 没有重复依赖"
                ((PASS_COUNT++))
            else
                log_warning "$file 有重复依赖:"
                echo "$duplicates"
                ((WARN_COUNT++))
            fi
        else
            log_warning "$file 不存在"
            ((WARN_COUNT++))
        fi
    done
}

# 6. 验证脚本
validate_scripts() {
    log_info "===== 验证脚本 ====="
    
    local scripts_path="scripts"
    
    if [[ -d "$scripts_path" ]]; then
        local shell_scripts=("deploy.sh" "setup-local.sh" "health-check.sh" "backup.sh" "validate-config.sh")
        
        for script in "${shell_scripts[@]}"; do
            if [[ -f "$scripts_path/$script" ]]; then
                # 检查shebang
                local first_line=$(head -n 1 "$scripts_path/$script")
                if [[ "$first_line" == "#!/bin/bash" ]] || [[ "$first_line" == "#!/bin/sh" ]]; then
                    log_success "$script 有正确的shebang"
                    ((PASS_COUNT++))
                else
                    log_warning "$script 缺少shebang"
                    ((WARN_COUNT++))
                fi
                
                # 检查执行权限
                if [[ -x "$scripts_path/$script" ]]; then
                    log_success "$script 有执行权限"
                    ((PASS_COUNT++))
                else
                    log_warning "$script 缺少执行权限 (运行: chmod +x $scripts_path/$script)"
                    ((WARN_COUNT++))
                fi
                
                # Bash语法检查
                if bash -n "$scripts_path/$script" 2>/dev/null; then
                    log_success "$script Bash语法正确"
                    ((PASS_COUNT++))
                else
                    log_error "$script Bash语法错误"
                    ((FAIL_COUNT++))
                fi
            else
                log_warning "$script 不存在"
                ((WARN_COUNT++))
            fi
        done
    else
        log_warning "脚本目录不存在"
        ((WARN_COUNT++))
    fi
}

# 7. 验证文档
validate_documentation() {
    log_info "===== 验证文档 ====="
    
    local docs_path="docs"
    local required_docs=("architecture.md" "deployment.md" "operations.md" "troubleshooting.md")
    local found_count=0
    
    for doc in "${required_docs[@]}"; do
        if [[ -f "$docs_path/$doc" ]]; then
            log_success "找到文档: $doc"
            ((found_count++))
            ((PASS_COUNT++))
        else
            log_warning "缺少文档: $doc"
            ((WARN_COUNT++))
        fi
    done
    
    log_info "文档覆盖率: $found_count/${#required_docs[@]}"
}

# 8. 验证Makefile
validate_makefile() {
    log_info "===== 验证 Makefile ====="
    
    if [[ -f "Makefile" ]]; then
        # 检查必要的target
        local required_targets=("help" "test" "build" "deploy")
        local found_targets=0
        
        for target in "${required_targets[@]}"; do
            if grep -q "^$target:" Makefile; then
                ((found_targets++))
            fi
        done
        
        if [[ $found_targets -eq ${#required_targets[@]} ]]; then
            log_success "Makefile 包含所有必要target"
            ((PASS_COUNT++))
        else
            log_warning "Makefile 缺少部分target ($found_targets/${#required_targets[@]})"
            ((WARN_COUNT++))
        fi
        
        # Makefile语法检查
        if check_command make; then
            if make -n help &> /dev/null; then
                log_success "Makefile 语法正确"
                ((PASS_COUNT++))
            else
                log_error "Makefile 语法错误"
                ((FAIL_COUNT++))
            fi
        fi
    else
        log_warning "Makefile 不存在"
        ((WARN_COUNT++))
    fi
}

# 9. 验证pre-commit配置
validate_precommit() {
    log_info "===== 验证 Pre-commit 配置 ====="
    
    if [[ -f ".pre-commit-config.yaml" ]]; then
        if grep -q "repos:" .pre-commit-config.yaml; then
            log_success ".pre-commit-config.yaml 格式正确"
            ((PASS_COUNT++))
        else
            log_warning ".pre-commit-config.yaml 可能格式不正确"
            ((WARN_COUNT++))
        fi
        
        # YAML语法检查
        if check_command python3; then
            if python3 -c "import yaml; yaml.safe_load(open('.pre-commit-config.yaml'))" 2>/dev/null; then
                log_success ".pre-commit-config.yaml YAML语法正确"
                ((PASS_COUNT++))
            else
                log_error ".pre-commit-config.yaml YAML语法错误"
                ((FAIL_COUNT++))
            fi
        fi
    else
        log_warning ".pre-commit-config.yaml 不存在"
        ((WARN_COUNT++))
    fi
}

# 主函数
main() {
    echo "========================================"
    echo "  配置验证工具"
    echo "========================================"
    echo ""
    
    # 执行所有验证
    validate_docker
    validate_terraform
    validate_github_actions
    validate_monitoring
    validate_python_deps
    validate_scripts
    validate_documentation
    validate_makefile
    validate_precommit
    
    # 输出总结
    echo ""
    echo "========================================"
    echo "  验证结果总结"
    echo "========================================"
    echo ""
    echo "通过: $PASS_COUNT"
    echo "失败: $FAIL_COUNT"
    echo "警告: $WARN_COUNT"
    echo ""
    
    local total=$((PASS_COUNT + FAIL_COUNT + WARN_COUNT))
    local pass_rate=$((PASS_COUNT * 100 / total))
    
    echo "通过率: $pass_rate%"
    echo ""
    
    if [[ $FAIL_COUNT -eq 0 ]]; then
        echo -e "${GREEN}✓ 所有关键验证通过!${NC}"
        exit 0
    else
        echo -e "${RED}✗ 部分验证失败，请检查上述错误${NC}"
        exit 1
    fi
}

# 执行主函数
main "$@"
