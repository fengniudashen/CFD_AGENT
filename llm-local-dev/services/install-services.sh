#!/usr/bin/env bash
# services/install-services.sh - 安装systemd服务

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# 检查是否为root
if [[ $EUID -ne 0 ]]; then
    log_error "请使用sudo运行此脚本"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
INSTALL_DIR="/opt/llm-local-dev"
CURRENT_USER=${SUDO_USER:-$(whoami)}

log_info "安装systemd服务..."
log_info "项目目录: $PROJECT_ROOT"
log_info "安装目录: $INSTALL_DIR"
log_info "运行用户: $CURRENT_USER"

# 创建符号链接（如果项目不在/opt下）
if [[ "$PROJECT_ROOT" != "$INSTALL_DIR" ]]; then
    log_info "创建符号链接: $INSTALL_DIR -> $PROJECT_ROOT"
    ln -sf "$PROJECT_ROOT" "$INSTALL_DIR"
fi

# 安装服务文件
for service_file in "$SCRIPT_DIR"/*.service; do
    if [[ -f "$service_file" ]]; then
        SERVICE_NAME=$(basename "$service_file")
        log_info "安装服务: $SERVICE_NAME"

        # 替换用户占位符
        sed "s/%i/$CURRENT_USER/g" "$service_file" > "/etc/systemd/system/$SERVICE_NAME"
    fi
done

# 重新加载systemd配置
systemctl daemon-reload

# 提供启用指令
echo ""
log_info "✅ 服务安装完成！"
echo ""
echo "可用命令："
echo "  # 启用开机自启"
echo "  sudo systemctl enable nanbeige-fast"
echo "  sudo systemctl enable litellm-router"
echo ""
echo "  # 启动服务"
echo "  sudo systemctl start nanbeige-fast"
echo "  sudo systemctl start litellm-router"
echo ""
echo "  # 查看状态"
echo "  sudo systemctl status nanbeige-fast"
echo "  sudo systemctl status litellm-router"
echo ""
echo "  # 查看日志"
echo "  sudo journalctl -u nanbeige-fast -f"
echo "  sudo journalctl -u litellm-router -f"
echo ""
echo "  # 停止服务"
echo "  sudo systemctl stop nanbeige-fast"
echo "  sudo systemctl stop litellm-router"
