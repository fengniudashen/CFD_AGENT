#!/usr/bin/env bash
# scripts/install.sh - 自动安装所有依赖

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# 检测操作系统
if [[ "$OSTYPE" == "linux-gnu"* ]]; then
    OS="linux"
elif [[ "$OSTYPE" == "darwin"* ]]; then
    OS="macos"
elif [[ "$OSTYPE" == "msys" ]] || [[ "$OSTYPE" == "cygwin" ]] || [[ "$OSTYPE" == "win32" ]]; then
    OS="windows"
else
    log_error "不支持的操作系统: $OSTYPE"
    exit 1
fi

log_info "开始安装依赖 (OS: $OS)"

# 获取项目根目录
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# 1. 系统包
if [[ "$OS" == "linux" ]]; then
    log_info "更新APT包管理器..."
    sudo apt update && sudo apt upgrade -y

    log_info "安装编译工具..."
    sudo apt install -y \
        build-essential \
        cmake \
        git \
        wget \
        curl \
        jq \
        python3 \
        python3-pip \
        python3-venv \
        nvidia-cuda-toolkit \
        libcublas-dev-12-0 \
        nvtop \
        htop
elif [[ "$OS" == "macos" ]]; then
    log_info "安装Homebrew依赖..."
    brew install cmake git wget curl jq python@3.11
elif [[ "$OS" == "windows" ]]; then
    log_info "Windows环境检测..."
    log_warn "请确保已安装: Visual Studio Build Tools, CMake, Git, Python 3.10+, CUDA Toolkit"
    log_warn "推荐使用WSL2进行完整部署"
fi

# 2. 验证CUDA
log_info "验证CUDA安装..."
if command -v nvcc &> /dev/null; then
    nvcc --version
    nvidia-smi
else
    log_warn "未检测到CUDA，GPU加速将不可用"
fi

# 3. 创建Python虚拟环境
log_info "创建Python虚拟环境..."
cd "$PROJECT_ROOT"

if [[ "$OS" == "windows" ]]; then
    python -m venv venv
    source venv/Scripts/activate
else
    python3 -m venv venv
    source venv/bin/activate
fi

# 4. 安装Python依赖
log_info "安装Python包..."
pip install --upgrade pip setuptools wheel
pip install -r requirements.txt

# 5. 创建必要目录
log_info "创建项目目录..."
mkdir -p models logs benchmarks/results agents/llamaindex/docs

# 6. 设置环境变量
if [[ ! -f .env ]]; then
    log_info "创建.env文件..."
    cat > .env << 'EOF'
# LiteLLM配置
LITELLM_BASE_URL=http://127.0.0.1:8000
LITELLM_API_KEY=local-dev-key

# 模型路径（可选覆盖）
MODEL_DIR=./models

# 日志级别
LOG_LEVEL=INFO
EOF
fi

log_info "✅ 依赖安装完成！"
log_info "下一步: 运行 ./scripts/compile-llama.sh 编译llama.cpp"
