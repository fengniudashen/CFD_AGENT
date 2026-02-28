#!/usr/bin/env bash
# scripts/start-litellm.sh - 启动LiteLLM Router

set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

CONFIG_FILE="configs/litellm-router.yaml"
PORT=8000

log_info "🚀 启动LiteLLM Router"

# 检查配置文件
if [[ ! -f "$CONFIG_FILE" ]]; then
    log_error "配置文件不存在: $CONFIG_FILE"
    exit 1
fi

# 检查端口
if lsof -Pi :$PORT -sTCP:LISTEN -t >/dev/null 2>&1; then
    log_warn "端口 $PORT 已占用，停止旧进程..."
    pkill -f "litellm.*--port $PORT" 2>/dev/null || true
    sleep 2
fi

# 激活虚拟环境
if [[ -f "venv/bin/activate" ]]; then
    source venv/bin/activate
elif [[ -f "venv/Scripts/activate" ]]; then
    source venv/Scripts/activate
else
    log_warn "未找到虚拟环境，使用系统Python"
fi

# 确保日志目录存在
mkdir -p logs

# 启动服务
nohup litellm \
    --config "$CONFIG_FILE" \
    --port $PORT \
    --detailed_debug \
    > logs/litellm.log 2>&1 &

PID=$!
echo $PID > /tmp/litellm.pid

log_info "✅ LiteLLM已启动，PID: $PID"
log_info "🌐 统一API地址: http://localhost:$PORT"
log_info "📋 日志文件: logs/litellm.log"

# 等待服务就绪
log_info "⏳ 等待服务启动..."
for i in {1..15}; do
    if curl -s http://localhost:$PORT/health > /dev/null 2>&1; then
        log_info "✅ LiteLLM服务已就绪！"
        exit 0
    fi
    sleep 1
    echo -n "."
done

log_warn "LiteLLM启动可能需要更长时间，请查看日志: logs/litellm.log"
exit 0
