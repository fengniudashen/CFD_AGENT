#!/usr/bin/env bash
# scripts/monitor.sh - 实时监控面板

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

while true; do
    clear
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo -e "${BLUE}  🖥️  本地AI开发环境监控面板${NC}"
    echo -e "${CYAN}  ⏰ $(date '+%Y-%m-%d %H:%M:%S')${NC}"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

    # GPU状态
    echo ""
    echo -e "${GREEN}🎮 GPU状态${NC}"
    if command -v nvidia-smi &> /dev/null; then
        nvidia-smi --query-gpu=index,name,temperature.gpu,utilization.gpu,utilization.memory,memory.used,memory.total \
            --format=csv,noheader,nounits 2>/dev/null | \
            awk -F',' '{printf "  GPU %s | %s | 🌡️ %s°C | GPU:%s%% | VRAM:%s%% | %sMB/%sMB\n", $1,$2,$3,$4,$5,$6,$7}'
    else
        echo -e "  ${YELLOW}nvidia-smi 不可用${NC}"
    fi

    # CPU状态
    echo ""
    echo -e "${GREEN}💻 CPU状态${NC}"
    if [[ "$(uname -s)" == "Linux" ]]; then
        CPU_USAGE=$(top -bn1 | grep "Cpu(s)" | awk '{print 100-$8}')
        NPROC=$(nproc)
        printf "  CPU占用: %.1f%% | 核心数: %s\n" "$CPU_USAGE" "$NPROC"
    elif [[ "$(uname -s)" == "Darwin" ]]; then
        CPU_USAGE=$(ps -A -o %cpu | awk '{s+=$1} END {print s}')
        NPROC=$(sysctl -n hw.ncpu)
        printf "  CPU占用: %.1f%% | 核心数: %s\n" "$CPU_USAGE" "$NPROC"
    else
        echo "  CPU信息: 请使用任务管理器查看"
    fi

    # 内存状态
    echo ""
    echo -e "${GREEN}🧠 内存状态${NC}"
    if command -v free &> /dev/null; then
        free -h | grep Mem | awk '{printf "  已用:%s / 总计:%s | 可用:%s\n", $3,$2,$7}'
    else
        echo "  内存信息: 请使用系统监控工具查看"
    fi

    # 运行中的模型
    echo ""
    echo -e "${GREEN}🤖 运行中的模型${NC}"

    MODEL_FOUND=false
    for port in 8080 8081 8082 8090; do
        PID=$(lsof -ti:$port 2>/dev/null || echo "")
        if [[ -n "$PID" ]]; then
            MODEL_FOUND=true
            MODEL_NAME=$(ps -p $PID -o args= 2>/dev/null | grep -oP '(?<=--model ).*?(?= |$)' | xargs basename 2>/dev/null || echo "unknown")
            MEM=$(ps -p $PID -o rss= 2>/dev/null | awk '{printf "%.1fGB", $1/1024/1024}' || echo "N/A")
            CPU=$(ps -p $PID -o %cpu= 2>/dev/null | awk '{printf "%.1f%%", $1}' || echo "N/A")

            # 从健康检查获取状态
            HEALTH=$(curl -s --max-time 2 http://localhost:$port/health 2>/dev/null | jq -r '.status' 2>/dev/null || echo "unknown")

            echo -e "  ${GREEN}✅${NC} 端口:$port | PID:$PID | 模型:$MODEL_NAME | 内存:$MEM | CPU:$CPU | 状态:$HEALTH"
        fi
    done
    if [[ "$MODEL_FOUND" == false ]]; then
        echo -e "  ${YELLOW}⚠️  无运行中的模型${NC}"
    fi

    # LiteLLM状态
    echo ""
    echo -e "${GREEN}🔀 LiteLLM Router${NC}"
    LITELLM_PID=$(lsof -ti:8000 2>/dev/null || echo "")
    if [[ -n "$LITELLM_PID" ]]; then
        LITELLM_HEALTH=$(curl -s --max-time 2 http://localhost:8000/health 2>/dev/null | head -c 100 || echo "unknown")
        echo -e "  ${GREEN}✅${NC} 运行中 | 端口:8000 | PID:$LITELLM_PID"
    else
        echo -e "  ${RED}❌${NC} 未运行"
    fi

    # 磁盘使用
    echo ""
    echo -e "${GREEN}💾 模型存储${NC}"
    if [[ -d "$PROJECT_ROOT/models" ]]; then
        MODEL_SIZE=$(du -sh "$PROJECT_ROOT/models" 2>/dev/null | awk '{print $1}')
        MODEL_COUNT=$(find "$PROJECT_ROOT/models" -name "*.gguf" 2>/dev/null | wc -l)
        echo "  模型目录: ${MODEL_SIZE:-N/A} | GGUF文件: ${MODEL_COUNT} 个"
    else
        echo "  模型目录不存在"
    fi

    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo -e "${YELLOW}💡 刷新间隔: 5s | 按 Ctrl+C 退出${NC}"

    sleep 5
done
