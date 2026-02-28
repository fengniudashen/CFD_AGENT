#!/usr/bin/env bash
# scripts/stop-model.sh - 停止模型服务

set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

if [[ $# -lt 1 ]]; then
    echo "Usage: $0 <config_name_or_port>"
    echo "Example: $0 nanbeige-3b-fast"
    echo "Example: $0 8080"
    echo ""
    echo "Special: $0 all  (停止所有模型)"
    exit 1
fi

INPUT=$1

stop_by_pid() {
    local PID=$1
    local NAME=$2

    if ps -p $PID > /dev/null 2>&1; then
        log_info "🛑 停止 $NAME (PID: $PID)"
        kill -15 $PID 2>/dev/null || true
        sleep 2
        if ps -p $PID > /dev/null 2>&1; then
            log_warn "进程未响应，强制终止..."
            kill -9 $PID 2>/dev/null || true
        fi
        log_info "✅ 进程已停止"
    else
        log_warn "PID $PID 不存在（进程可能已退出）"
    fi
}

# 停止所有模型
if [[ "$INPUT" == "all" ]]; then
    log_info "🛑 停止所有模型..."
    for PID_FILE in /tmp/*.pid; do
        if [[ -f "$PID_FILE" ]]; then
            PID=$(cat "$PID_FILE")
            NAME=$(basename "$PID_FILE" .pid)
            stop_by_pid "$PID" "$NAME"
            rm -f "$PID_FILE"
        fi
    done
    log_info "✅ 所有模型已停止"
    exit 0
fi

# 按端口或配置名停止
if [[ $INPUT =~ ^[0-9]+$ ]]; then
    # 端口号
    PID=$(lsof -ti:$INPUT 2>/dev/null || echo "")
    if [[ -n "$PID" ]]; then
        stop_by_pid "$PID" "端口:$INPUT"
    else
        log_warn "端口 $INPUT 未找到运行的进程"
    fi
else
    # 配置名
    PID_FILE="/tmp/${INPUT}.pid"
    if [[ -f "$PID_FILE" ]]; then
        PID=$(cat "$PID_FILE")
        stop_by_pid "$PID" "$INPUT"
        rm -f "$PID_FILE"
    else
        # 尝试通过进程名查找
        PID=$(pgrep -f "llama-server.*${INPUT}" 2>/dev/null || echo "")
        if [[ -n "$PID" ]]; then
            stop_by_pid "$PID" "$INPUT"
        else
            log_warn "未找到模型进程: $INPUT"
        fi
    fi
fi
