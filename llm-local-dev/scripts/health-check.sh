#!/usr/bin/env bash
# scripts/health-check.sh - 服务健康检查

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_pass() { echo -e "  ${GREEN}✅ PASS${NC} $1"; }
log_fail() { echo -e "  ${RED}❌ FAIL${NC} $1"; }
log_skip() { echo -e "  ${YELLOW}⏭️  SKIP${NC} $1"; }

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "  🏥 服务健康检查"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

TOTAL=0
PASSED=0
FAILED=0

check_service() {
    local name=$1
    local url=$2
    local port=$3
    TOTAL=$((TOTAL + 1))

    if curl -s --max-time 5 "$url" > /dev/null 2>&1; then
        log_pass "$name (端口:$port)"
        PASSED=$((PASSED + 1))
    else
        # 检查端口是否有进程监听
        if lsof -Pi :$port -sTCP:LISTEN -t >/dev/null 2>&1; then
            log_fail "$name (端口:$port - 进程存在但无响应)"
        else
            log_skip "$name (端口:$port - 未启动)"
        fi
        FAILED=$((FAILED + 1))
    fi
}

check_api() {
    local name=$1
    local url=$2
    local port=$3
    TOTAL=$((TOTAL + 1))

    RESPONSE=$(curl -s --max-time 10 "$url" \
        -H "Content-Type: application/json" \
        -d '{
            "model": "test",
            "messages": [{"role": "user", "content": "Hi"}],
            "max_tokens": 5
        }' 2>/dev/null)

    if echo "$RESPONSE" | jq -e '.choices[0].message.content' > /dev/null 2>&1; then
        CONTENT=$(echo "$RESPONSE" | jq -r '.choices[0].message.content' | head -c 50)
        log_pass "$name (API响应正常: $CONTENT...)"
        PASSED=$((PASSED + 1))
    else
        ERROR=$(echo "$RESPONSE" | jq -r '.error.message' 2>/dev/null || echo "$RESPONSE" | head -c 100)
        log_fail "$name (API响应异常: $ERROR)"
        FAILED=$((FAILED + 1))
    fi
}

# 1. 检查模型服务健康端点
echo "📡 模型服务健康检查："
check_service "Nanbeige-3B-Fast" "http://localhost:8080/health" "8080"
check_service "Qwen-27B-Code" "http://localhost:8081/health" "8081"
check_service "Qwen-35B-Fallback" "http://localhost:8082/health" "8082"
check_service "Nanbeige-3B-Deep (vLLM)" "http://localhost:8090/health" "8090"

echo ""

# 2. 检查LiteLLM Router
echo "🔀 LiteLLM Router检查："
check_service "LiteLLM Health" "http://localhost:8000/health" "8000"

echo ""

# 3. GPU检查
echo "🎮 硬件检查："
TOTAL=$((TOTAL + 1))
if command -v nvidia-smi &> /dev/null; then
    GPU_NAME=$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -1)
    GPU_MEM=$(nvidia-smi --query-gpu=memory.total --format=csv,noheader 2>/dev/null | head -1)
    log_pass "GPU: $GPU_NAME ($GPU_MEM)"
    PASSED=$((PASSED + 1))
else
    log_fail "GPU: nvidia-smi不可用"
    FAILED=$((FAILED + 1))
fi

TOTAL=$((TOTAL + 1))
if command -v nvcc &> /dev/null; then
    CUDA_VER=$(nvcc --version 2>/dev/null | grep "release" | awk '{print $6}' | tr -d ',')
    log_pass "CUDA: $CUDA_VER"
    PASSED=$((PASSED + 1))
else
    log_fail "CUDA: nvcc不可用"
    FAILED=$((FAILED + 1))
fi

echo ""

# 4. 文件检查
echo "📁 文件检查："
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

TOTAL=$((TOTAL + 1))
GGUF_COUNT=$(find "$PROJECT_ROOT/models" -name "*.gguf" 2>/dev/null | wc -l)
if [[ "$GGUF_COUNT" -gt 0 ]]; then
    log_pass "模型文件: 找到 $GGUF_COUNT 个GGUF文件"
    PASSED=$((PASSED + 1))
else
    log_fail "模型文件: 未找到GGUF文件"
    FAILED=$((FAILED + 1))
fi

TOTAL=$((TOTAL + 1))
LLAMA_FOUND=false
for path in "$PROJECT_ROOT/llama.cpp/build/bin/llama-server" "$PROJECT_ROOT/llama.cpp/build/bin/Release/llama-server.exe"; do
    if [[ -f "$path" ]]; then
        LLAMA_FOUND=true
        break
    fi
done
if [[ "$LLAMA_FOUND" == true ]]; then
    log_pass "llama-server: 已编译"
    PASSED=$((PASSED + 1))
else
    log_fail "llama-server: 未找到（请运行 compile-llama.sh）"
    FAILED=$((FAILED + 1))
fi

# 总结
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo -e "  📊 检查结果: ${GREEN}通过 $PASSED${NC} / ${RED}失败 $FAILED${NC} / 总计 $TOTAL"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if [[ "$FAILED" -gt 0 ]]; then
    exit 1
fi
exit 0
