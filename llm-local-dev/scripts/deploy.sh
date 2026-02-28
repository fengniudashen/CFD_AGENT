#!/usr/bin/env bash
# scripts/deploy.sh - 一键部署脚本（集成所有步骤）

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }
log_step() { echo -e "${BLUE}[STEP]${NC} $1"; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo -e "${BLUE}  🚀 本地AI开发环境 - 一键部署${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# 记录开始时间
START_TIME=$(date +%s)

# Step 1: 安装依赖
log_step "1/6 安装系统依赖和Python包..."
if [[ ! -d "venv" ]]; then
    "$SCRIPT_DIR/install.sh"
else
    log_info "虚拟环境已存在，跳过安装"
    # 确保激活虚拟环境
    if [[ -f "venv/bin/activate" ]]; then
        source venv/bin/activate
    elif [[ -f "venv/Scripts/activate" ]]; then
        source venv/Scripts/activate
    fi
fi

# Step 2: 编译llama.cpp
log_step "2/6 编译llama.cpp..."
LLAMA_READY=false
for path in "llama.cpp/build/bin/llama-server" "llama.cpp/build/bin/Release/llama-server.exe" "llama.cpp/build/bin/llama-server.exe"; do
    if [[ -f "$path" ]]; then
        LLAMA_READY=true
        break
    fi
done

if [[ "$LLAMA_READY" == false ]]; then
    "$SCRIPT_DIR/compile-llama.sh"
else
    log_info "llama.cpp已编译，跳过"
fi

# Step 3: 检查模型文件
log_step "3/6 检查模型文件..."
mkdir -p models
GGUF_COUNT=$(find models -name "*.gguf" 2>/dev/null | wc -l)
if [[ "$GGUF_COUNT" -eq 0 ]]; then
    log_warn "⚠️  未找到GGUF模型文件"
    log_warn "请将模型文件下载到 models/ 目录"
    log_warn "推荐模型: Nanbeige4.1-3B-Q4_K_M.gguf"
    echo ""
    echo "下载提示："
    echo "  cd models"
    echo "  # 从HuggingFace下载"
    echo "  wget -O Nanbeige4.1-3B-Q4_K_M.gguf <huggingface-url>"
    echo ""
    read -p "模型是否已准备好？(y/N): " CONFIRM
    if [[ "$CONFIRM" != "y" && "$CONFIRM" != "Y" ]]; then
        log_error "请先下载模型文件后重新运行部署"
        exit 1
    fi
else
    log_info "找到 $GGUF_COUNT 个GGUF模型文件"
    find models -name "*.gguf" -exec ls -lh {} \; | awk '{print "  📦 " $NF " (" $5 ")"}'
fi

# Step 4: 启动主力模型
log_step "4/6 启动主力模型..."
if [[ -f "models/Nanbeige4.1-3B-Q4_K_M.gguf" ]]; then
    "$SCRIPT_DIR/start-model.sh" nanbeige-3b-fast || log_warn "模型启动失败，请检查日志"
else
    # 尝试启动第一个找到的模型配置
    FIRST_MODEL=$(find models -name "*.gguf" | head -1)
    if [[ -n "$FIRST_MODEL" ]]; then
        log_warn "未找到默认模型，跳过自动启动"
        log_warn "请手动运行: ./scripts/start-model.sh <config_name>"
    fi
fi

# Step 5: 启动LiteLLM Router
log_step "5/6 启动LiteLLM Router..."
"$SCRIPT_DIR/start-litellm.sh" || log_warn "LiteLLM启动失败，请检查日志"

# Step 6: 健康检查
log_step "6/6 执行健康检查..."
"$SCRIPT_DIR/health-check.sh" || true

# 计算部署耗时
END_TIME=$(date +%s)
ELAPSED=$((END_TIME - START_TIME))

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo -e "${GREEN}  ✅ 部署完成！耗时: ${ELAPSED}s${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "🌐 服务地址："
echo "   LiteLLM Router: http://localhost:8000"
echo "   模型Web UI:     http://localhost:8080"
echo ""
echo "📖 快速开始："
echo "   ./scripts/monitor.sh          # 启动监控面板"
echo "   ./scripts/switch-model.sh     # 切换模型"
echo "   python benchmarks/speed-test.py  # 性能测试"
echo ""
