#!/usr/bin/env bash
# scripts/convert-to-gguf.sh - BF16/FP16模型转GGUF辅助脚本

set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

if [[ $# -lt 2 ]]; then
    echo "Usage: $0 <input_dir> <output_file> [quantization_type]"
    echo ""
    echo "Arguments:"
    echo "  input_dir         HuggingFace模型目录（含safetensors）"
    echo "  output_file       输出GGUF文件路径"
    echo "  quantization_type 量化类型（默认: q4_k_m）"
    echo ""
    echo "Examples:"
    echo "  $0 models/Nanbeige4.1-3B-BF16 models/Nanbeige4.1-3B-Q4_K_M.gguf q4_k_m"
    echo "  $0 models/Nanbeige4.1-3B-BF16 models/Nanbeige4.1-3B-Q8_0.gguf q8_0"
    echo ""
    echo "Available quantization types:"
    echo "  q4_0, q4_1, q4_k_s, q4_k_m"
    echo "  q5_0, q5_1, q5_k_s, q5_k_m"
    echo "  q8_0"
    echo "  f16, f32"
    echo "  iq4_xs, iq4_nl"
    exit 1
fi

INPUT_DIR=$1
OUTPUT_FILE=$2
QUANT_TYPE=${3:-"q4_k_m"}

CONVERT_SCRIPT="$PROJECT_ROOT/llama.cpp/convert-hf-to-gguf.py"
QUANTIZE_BIN="$PROJECT_ROOT/llama.cpp/build/bin/llama-quantize"

# 检查输入目录
if [[ ! -d "$INPUT_DIR" ]]; then
    log_error "输入目录不存在: $INPUT_DIR"
    exit 1
fi

# 检查转换脚本
if [[ ! -f "$CONVERT_SCRIPT" ]]; then
    log_error "转换脚本不存在: $CONVERT_SCRIPT"
    log_error "请先运行: ./scripts/compile-llama.sh"
    exit 1
fi

# Step 1: 转换为F16 GGUF
TEMP_F16="${OUTPUT_FILE%.gguf}-f16.gguf"
log_info "📝 Step 1: 转换为F16 GGUF..."
log_info "输入: $INPUT_DIR"
log_info "输出: $TEMP_F16"

python3 "$CONVERT_SCRIPT" \
    "$INPUT_DIR" \
    --outfile "$TEMP_F16" \
    --outtype f16

log_info "✅ F16转换完成"

# Step 2: 量化
if [[ "$QUANT_TYPE" != "f16" && "$QUANT_TYPE" != "f32" ]]; then
    log_info "📝 Step 2: 量化为 $QUANT_TYPE..."

    # 检查量化工具
    if [[ ! -f "$QUANTIZE_BIN" ]]; then
        # 尝试Windows路径
        QUANTIZE_BIN="$PROJECT_ROOT/llama.cpp/build/bin/Release/llama-quantize.exe"
    fi

    if [[ ! -f "$QUANTIZE_BIN" ]]; then
        log_error "量化工具不存在，请先编译llama.cpp"
        exit 1
    fi

    "$QUANTIZE_BIN" "$TEMP_F16" "$OUTPUT_FILE" "${QUANT_TYPE^^}"

    # 删除临时F16文件
    rm -f "$TEMP_F16"
    log_info "✅ 量化完成: $OUTPUT_FILE"
else
    mv "$TEMP_F16" "$OUTPUT_FILE"
    log_info "✅ 转换完成（无量化）: $OUTPUT_FILE"
fi

# 输出文件信息
FILE_SIZE=$(ls -lh "$OUTPUT_FILE" | awk '{print $5}')
log_info "📦 文件大小: $FILE_SIZE"
log_info "🎉 模型转换完成！"
