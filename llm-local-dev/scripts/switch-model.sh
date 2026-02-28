#!/usr/bin/env bash
# scripts/switch-model.sh - 快速切换模型

set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

log_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ $# -lt 2 ]]; then
    echo "Usage: $0 <from_config> <to_config>"
    echo "Example: $0 nanbeige-3b-fast qwen-27b-code"
    echo ""
    echo "Available configs:"
    ls "$SCRIPT_DIR/../configs/"*.json 2>/dev/null | xargs -n1 basename | sed 's/.json$//'
    exit 1
fi

OLD=$1
NEW=$2

log_info "🔄 切换模型: $OLD -> $NEW"

# 停止旧模型
log_info "⏹️  停止旧模型 ($OLD)..."
"$SCRIPT_DIR/stop-model.sh" "$OLD"
sleep 2

# 启动新模型
log_info "▶️  启动新模型 ($NEW)..."
"$SCRIPT_DIR/start-model.sh" "$NEW"

log_info "✅ 模型切换完成！"
