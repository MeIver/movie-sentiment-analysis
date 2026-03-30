#!/bin/bash
# 备份脚本 - 备份模型和数据

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

BACKUP_DIR="${BACKUP_DIR:-./backups}"
S3_BUCKET="${S3_BUCKET:-sentiment-model-backups}"
RETENTION_DAYS="${RETENTION_DAYS:-30}"

log_info() { echo -e "${BLUE}[INFO]${NC} $1"; }
log_success() { echo -e "${GREEN}[SUCCESS]${NC} $1"; }
log_warning() { echo -e "${YELLOW}[WARNING]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# 创建备份
create_backup() {
    local timestamp=$(date +%Y%m%d_%H%M%S)
    local backup_name="backup_${timestamp}"
    local backup_path="${BACKUP_DIR}/${backup_name}"
    
    log_info "创建备份: $backup_name"
    
    mkdir -p "$backup_path"
    
    # 备份模型
    if [ -d "models" ]; then
        log_info "备份模型..."
        cp -r models "$backup_path/"
    fi
    
    # 备份数据
    if [ -d "data" ]; then
        log_info "备份数据..."
        cp -r data "$backup_path/"
    fi
    
    # 备份配置
    if [ -d "infrastructure" ]; then
        log_info "备份基础设施配置..."
        cp -r infrastructure "$backup_path/"
    fi
    
    # 创建元数据
    cat > "$backup_path/metadata.json" << EOF
{
    "backup_name": "$backup_name",
    "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
    "version": "$(git describe --tags --always 2>/dev/null || echo 'unknown')",
    "git_commit": "$(git rev-parse HEAD 2>/dev/null || echo 'unknown')",
    "hostname": "$(hostname)"
}
EOF
    
    # 压缩备份
    log_info "压缩备份..."
    tar -czf "${backup_path}.tar.gz" -C "$BACKUP_DIR" "$backup_name"
    rm -rf "$backup_path"
    
    log_success "备份创建完成: ${backup_path}.tar.gz"
    
    # 上传到S3
    if command -v aws &> /dev/null; then
        log_info "上传到S3..."
        aws s3 cp "${backup_path}.tar.gz" "s3://${S3_BUCKET}/backups/"
        log_success "备份已上传到S3"
    fi
    
    echo "$backup_name"
}

# 列出备份
list_backups() {
    log_info "本地备份列表:"
    if [ -d "$BACKUP_DIR" ]; then
        ls -lh "$BACKUP_DIR"/*.tar.gz 2>/dev/null || log_warning "无本地备份"
    else
        log_warning "备份目录不存在"
    fi
    
    if command -v aws &> /dev/null; then
        log_info "S3备份列表:"
        aws s3 ls "s3://${S3_BUCKET}/backups/" 2>/dev/null || log_warning "无S3备份"
    fi
}

# 恢复备份
restore_backup() {
    local backup_file="$1"
    
    if [ -z "$backup_file" ]; then
        log_error "请指定备份文件"
        exit 1
    fi
    
    log_warning "即将从备份恢复: $backup_file"
    read -p "确定要继续吗? (yes/no): " confirm
    
    if [[ "$confirm" != "yes" ]]; then
        log_info "操作已取消"
        exit 0
    fi
    
    # 从S3下载
    if [[ "$backup_file" == s3://* ]]; then
        log_info "从S3下载备份..."
        aws s3 cp "$backup_file" "${BACKUP_DIR}/"
        backup_file="${BACKUP_DIR}/$(basename $backup_file)"
    fi
    
    # 解压备份
    log_info "解压备份..."
    tar -xzf "$backup_file" -C "$BACKUP_DIR"
    
    local backup_name=$(basename "$backup_file" .tar.gz)
    local backup_path="${BACKUP_DIR}/${backup_name}"
    
    # 恢复文件
    log_info "恢复模型..."
    if [ -d "$backup_path/models" ]; then
        rm -rf models
        cp -r "$backup_path/models" .
    fi
    
    log_info "恢复数据..."
    if [ -d "$backup_path/data" ]; then
        rm -rf data
        cp -r "$backup_path/data" .
    fi
    
    # 清理
    rm -rf "$backup_path"
    
    log_success "恢复完成"
}

# 清理旧备份
cleanup_backups() {
    log_info "清理${RETENTION_DAYS}天前的备份..."
    
    # 清理本地备份
    if [ -d "$BACKUP_DIR" ]; then
        find "$BACKUP_DIR" -name "backup_*.tar.gz" -mtime +$RETENTION_DAYS -delete
        log_success "本地旧备份已清理"
    fi
    
    # 清理S3备份
    if command -v aws &> /dev/null; then
        local cutoff_date=$(date -d "${RETENTION_DAYS} days ago" +%Y-%m-%d)
        aws s3 ls "s3://${S3_BUCKET}/backups/" | \
            while read -r line; do
                local file_date=$(echo "$line" | awk '{print $1}')
                local file_name=$(echo "$line" | awk '{print $4}')
                if [[ "$file_date" < "$cutoff_date" ]]; then
                    aws s3 rm "s3://${S3_BUCKET}/backups/$file_name"
                fi
            done
        log_success "S3旧备份已清理"
    fi
}

# 显示帮助
show_help() {
    cat << EOF
Usage: $0 [COMMAND] [OPTIONS]

备份管理脚本

Commands:
    create          创建新备份
    list            列出所有备份
    restore <file>  从备份恢复
    cleanup         清理旧备份

Options:
    -d, --dir       备份目录 [默认: ./backups]
    -b, --bucket    S3存储桶 [默认: sentiment-model-backups]
    -r, --retention 保留天数 [默认: 30]
    -h, --help      显示帮助

Examples:
    $0 create
    $0 list
    $0 restore backups/backup_20240101_120000.tar.gz
    $0 cleanup
EOF
}

# 主函数
main() {
    case "${1:-}" in
        create)
            create_backup
            ;;
        list)
            list_backups
            ;;
        restore)
            restore_backup "$2"
            ;;
        cleanup)
            cleanup_backups
            ;;
        -h|--help|help)
            show_help
            ;;
        *)
            log_error "未知命令: $1"
            show_help
            exit 1
            ;;
    esac
}

main "$@"
