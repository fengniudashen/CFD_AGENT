#!/usr/bin/env bash
# scripts/start-model.sh - 通用模型启动脚本（基于JSON配置）

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# 获取项目根目录
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

# 参数检查
if [[ $# -lt 1 ]]; then
    log_error "Usage: $0 <config_name> [--force]"
    echo "Example: $0 nanbeige-3b-fast"
    echo ""
    echo "Available configs:"
    ls configs/*.json 2>/dev/null | xargs -n1 basename | sed 's/.json$//'
    exit 1
fi

CONFIG_NAME=$1
FORCE_RESTART=${2:-""}
CONFIG_FILE="configs/${CONFIG_NAME}.json"

# 检测llama-server路径（兼容Linux和Windows）
LLAMA_SERVER=""
if [[ -f "llama.cpp/build/bin/llama-server" ]]; then
    LLAMA_SERVER="llama.cpp/build/bin/llama-server"
elif [[ -f "llama.cpp/build/bin/Release/llama-server.exe" ]]; then
    LLAMA_SERVER="llama.cpp/build/bin/Release/llama-server.exe"
elif [[ -f "llama.cpp/build/bin/llama-server.exe" ]]; then
    LLAMA_SERVER="llama.cpp/build/bin/llama-server.exe"
fi

# 检查配置文件
if [[ ! -f "$CONFIG_FILE" ]]; then
    log_error "配置文件不存在: $CONFIG_FILE"
    exit 1
fi

# 检查llama-server
if [[ -z "$LLAMA_SERVER" ]]; then
    log_error "llama-server未编译，请先运行: ./scripts/compile-llama.sh"
    exit 1
fi

# 解析JSON配置
MODEL_PATH=$(jq -r '.model_path' "$CONFIG_FILE")
PORT=$(jq -r '.port' "$CONFIG_FILE")
GPU_LAYERS=$(jq -r '.gpu.layers' "$CONFIG_FILE")
FLASH_ATTN=$(jq -r '.gpu.flash_attention' "$CONFIG_FILE")
CTX_SIZE=$(jq -r '.context.size' "$CONFIG_FILE")
CACHE_K=$(jq -r '.context.cache_k_type' "$CONFIG_FILE")
CACHE_V=$(jq -r '.context.cache_v_type' "$CONFIG_FILE")
THREADS=$(jq -r '.performance.threads' "$CONFIG_FILE")
BATCH=$(jq -r '.performance.batch_size' "$CONFIG_FILE")
UBATCH=$(jq -r '.performance.ubatch_size' "$CONFIG_FILE")
TEMP=$(jq -r '.sampling.temperature' "$CONFIG_FILE")
TOP_P=$(jq -r '.sampling.top_p' "$CONFIG_FILE")
REPEAT_PENALTY=$(jq -r '.sampling.repeat_penalty' "$CONFIG_FILE")
ENABLE_WEBUI=$(jq -r '.server.enable_webui' "$CONFIG_FILE")

# 解析模型路径（相对于configs目录转换为相对于项目根目录）
if [[ "$MODEL_PATH" == ../* ]]; then
    MODEL_PATH="${MODEL_PATH#../}"
fi

# 检查模型文件
if [[ ! -f "$MODEL_PATH" ]]; then
    log_error "模型文件不存在: $MODEL_PATH"
    log_error "请将GGUF模型文件放入 models/ 目录"
    exit 1
fi

# 检查端口占用
if lsof -Pi :$PORT -sTCP:LISTEN -t >/dev/null 2>&1; then
    if [[ "$FORCE_RESTART" == "--force" ]]; then
        log_warn "端口 $PORT 已占用，强制停止旧进程..."
        "$SCRIPT_DIR/stop-model.sh" "$CONFIG_NAME"
        sleep 2
    else
        log_error "端口 $PORT 已被占用，使用 --force 参数强制重启"
        exit 1
    fi
fi

# 构建启动参数
EXTRA_PARAMS=""
if [[ "$FLASH_ATTN" == "true" ]]; then
    EXTRA_PARAMS="$EXTRA_PARAMS --flash-attn"
fi

if [[ "$ENABLE_WEBUI" == "true" ]]; then
    EXTRA_PARAMS="$EXTRA_PARAMS --webui"
fi

# 确保日志目录存在
mkdir -p logs

# 启动服务
log_info "🚀 启动模型: $CONFIG_NAME"
log_info "📂 模型路径: $MODEL_PATH"
log_info "🔌 端口: $PORT"
log_info "🎮 GPU层数: $GPU_LAYERS"
log_info "📊 上下文: $CTX_SIZE"
log_info "🧵 线程数: $THREADS"

nohup "$LLAMA_SERVER" \
    --model "$MODEL_PATH" \
    --n-gpu-layers $GPU_LAYERS \
    --ctx-size $CTX_SIZE \
    $EXTRA_PARAMS \
    --cache-type-k $CACHE_K \
    --cache-type-v $CACHE_V \
    --threads $THREADS \
    --batch-size $BATCH \
    --ubatch-size $UBATCH \
    --temp $TEMP \
    --top-p $TOP_P \
    --repeat-penalty $REPEAT_PENALTY \
    --host 0.0.0.0 \
    --port $PORT \
    --api-key none \
    --metrics \
    > "logs/${CONFIG_NAME}.log" 2>&1 &

PID=$!
echo $PID > "/tmp/${CONFIG_NAME}.pid"

log_info "✅ 模型已启动，PID: $PID"
log_info "📋 日志文件: logs/${CONFIG_NAME}.log"
log_info "🌐 API地址: http://localhost:$PORT/v1"
if [[ "$ENABLE_WEBUI" == "true" ]]; then
    log_info "🖥️  Web UI: http://localhost:$PORT"
fi

# 等待服务就绪
log_info "⏳ 等待服务启动..."
for i in {1..60}; do
    if curl -s http://localhost:$PORT/health > /dev/null 2>&1; then
        log_info "✅ 服务已就绪！（耗时 ${i}s）"
        exit 0
    fi
    sleep 1
    echo -n "."
done

log_warn "服务启动超时（60s），可能仍在加载模型"
log_warn "请继续等待并检查日志: logs/${CONFIG_NAME}.log"
exit 0
