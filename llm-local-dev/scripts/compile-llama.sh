#!/usr/bin/env bash
# scripts/compile-llama.sh - 编译llama.cpp（启用CUDA + Flash Attention）

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

log_info "开始编译llama.cpp..."

# 获取项目根目录
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

# 1. 克隆仓库（如果不存在）
if [[ ! -d llama.cpp ]]; then
    log_info "克隆llama.cpp仓库..."
    git clone https://github.com/ggerganov/llama.cpp.git
fi

cd llama.cpp

# 2. 更新到最新稳定版
git fetch --all --tags
LATEST_TAG=$(git describe --tags $(git rev-list --tags --max-count=1) 2>/dev/null || echo "master")
log_info "切换到最新稳定版: $LATEST_TAG"
git checkout "$LATEST_TAG" 2>/dev/null || log_warn "无法切换tag，使用当前分支"

# 3. 清理旧构建
rm -rf build

# 4. 检测CUDA架构
CUDA_ARCH="86"  # RTX A4500 (Ampere) = SM 86
if command -v nvidia-smi &> /dev/null; then
    DETECTED_ARCH=$(nvidia-smi --query-gpu=compute_cap --format=csv,noheader,nounits 2>/dev/null | head -1 | tr -d '.')
    if [[ -n "$DETECTED_ARCH" ]]; then
        CUDA_ARCH="$DETECTED_ARCH"
        log_info "检测到GPU计算能力: sm_${CUDA_ARCH}"
    fi
fi

# 5. 配置CMake（关键参数）
log_info "配置CMake（CUDA + Flash Attention）..."

# 检测是否有CUDA
if command -v nvcc &> /dev/null; then
    cmake -B build \
        -DLLAMA_CUDA=ON \
        -DLLAMA_CUDA_F16=ON \
        -DLLAMA_FLASH_ATTN=ON \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_CUDA_ARCHITECTURES="$CUDA_ARCH"
else
    log_warn "未检测到CUDA，编译CPU版本..."
    cmake -B build \
        -DCMAKE_BUILD_TYPE=Release
fi

# 6. 编译（使用所有CPU核心）
NPROC=$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)
log_info "开始编译（使用 $NPROC 个核心）..."
cmake --build build --config Release -j"$NPROC"

# 7. 验证编译结果
LLAMA_SERVER=""
if [[ -f build/bin/llama-server ]]; then
    LLAMA_SERVER="build/bin/llama-server"
elif [[ -f build/bin/Release/llama-server.exe ]]; then
    LLAMA_SERVER="build/bin/Release/llama-server.exe"
elif [[ -f build/bin/llama-server.exe ]]; then
    LLAMA_SERVER="build/bin/llama-server.exe"
fi

if [[ -n "$LLAMA_SERVER" ]]; then
    log_info "✅ 编译成功！"
    "$LLAMA_SERVER" --version 2>/dev/null || log_warn "无法获取版本信息"
    log_info "llama.cpp已就绪，可执行文件: $(pwd)/$LLAMA_SERVER"
else
    log_error "编译失败：未找到llama-server可执行文件"
    log_error "请检查CMake和编译器输出"
    exit 1
fi
