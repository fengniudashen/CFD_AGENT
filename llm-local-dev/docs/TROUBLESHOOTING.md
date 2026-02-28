# 故障排查手册

## 快速诊断

```bash
# 一键健康检查
./scripts/health-check.sh

# 查看系统状态
./scripts/monitor.sh

# 查看日志
tail -100 logs/nanbeige-fast.log
tail -100 logs/litellm.log
```

---

## 常见问题

### 1. 显存不足（OOM）

**症状**:
- 模型启动时崩溃
- nvidia-smi 显示显存占满
- 日志中出现 `CUDA out of memory` 或 `cudaMalloc failed`

**解决方案**:

```bash
# 方案A：降低上下文长度
# 修改 configs/*.json
"context": { "size": 8192 }

# 方案B：减少GPU层数（大模型）
"gpu": { "layers": 25 }

# 方案C：关闭其他模型释放显存
./scripts/stop-model.sh nanbeige-3b-fast

# 方案D：检查是否有其他程序占用GPU
nvidia-smi

# 方案E：使用更小的量化格式
# 例如从 Q8_0 切换到 Q4_K_M
```

### 2. Token速度慢

**症状**: 生成速度 < 10 t/s，明显低于预期

**排查步骤**:

```bash
# 1. 确认GPU是否在使用（应显示高利用率）
nvidia-smi

# 2. 检查GPU层数配置
grep "n-gpu-layers" logs/*.log

# 3. 确认Flash Attention是否启用
grep "flash" logs/*.log

# 4. 检查线程数是否正确
grep "threads" logs/*.log

# 5. 检查是否有其他进程竞争CPU/GPU
top
nvidia-smi
```

**常见原因**:
- GPU层数设置为0（纯CPU推理）
- 上下文过长导致显存交换
- 其他程序占用GPU
- 系统正在使用Swap分区

### 3. LiteLLM连接失败

**症状**: 请求返回 "Connection refused" 或超时

```bash
# 1. 检查后端模型服务
curl http://localhost:8080/health
curl http://localhost:8081/health

# 2. 检查LiteLLM Router
curl http://localhost:8000/health

# 3. 检查进程是否存在
lsof -i:8000
lsof -i:8080

# 4. 查看LiteLLM日志
tail -50 logs/litellm.log

# 5. 重启LiteLLM
./scripts/start-litellm.sh
```

### 4. 编译llama.cpp失败

**症状**: cmake 或 make 报错

```bash
# 1. 确认必备工具
cmake --version  # 需要 ≥3.14
gcc --version    # 或 g++
nvcc --version   # CUDA

# 2. 内存不足无法编译
# 减少并行度
cmake --build build -j4  # 而非 -j$(nproc)

# 3. CUDA版本不匹配
# 确保CUDA Toolkit和Driver版本匹配
nvidia-smi  # 查看Driver支持的最高CUDA版本
nvcc --version  # 查看Toolkit版本

# 4. 完全清理重编译
cd llama.cpp
rm -rf build
cmake -B build -DLLAMA_CUDA=ON
cmake --build build --config Release -j$(nproc)
```

### 5. 模型加载失败

**症状**: llama-server 启动后立即退出

```bash
# 1. 检查模型文件完整性
ls -lh models/*.gguf
# 确认文件大小符合预期

# 2. 手动启动查看错误
./llama.cpp/build/bin/llama-server \
  --model models/Nanbeige4.1-3B-Q4_K_M.gguf \
  --n-gpu-layers -1 \
  --ctx-size 4096

# 3. 模型文件可能损坏，重新下载
md5sum models/your-model.gguf  # 与源站对比

# 4. 模型格式不兼容
# 确保使用最新版llama.cpp，旧版可能不支持新格式
```

### 6. 端口被占用

```bash
# 查看端口占用
lsof -i:8080
netstat -tlnp | grep 8080

# 杀掉占用进程
kill -9 $(lsof -ti:8080)

# 或使用停止脚本
./scripts/stop-model.sh 8080
```

### 7. vLLM启动失败

**症状**: vLLM报错或无法使用GPU

```bash
# 1. 确认vLLM版本
pip show vllm

# 2. 检查CUDA兼容性
python -c "import torch; print(torch.cuda.is_available())"

# 3. vLLM仅支持Linux
# Windows用户需要使用WSL2

# 4. 显存不足
# vLLM使用BF16，需要更多显存
# 3B模型约需6-8GB显存
```

---

## 日志分析

### 关键日志位置

| 日志文件 | 内容 |
|---------|------|
| `logs/nanbeige-fast.log` | Nanbeige-3B 服务日志 |
| `logs/qwen-27b.log` | Qwen-27B 服务日志 |
| `logs/qwen-35b.log` | Qwen-35B 服务日志 |
| `logs/litellm.log` | LiteLLM Router 日志 |

### 关键日志标识

```bash
# 模型加载成功
grep "model loaded" logs/*.log

# 模型加载失败
grep -i "error\|fail\|exception" logs/*.log

# 推理速度
grep "tokens_per_second" logs/*.log

# 内存使用
grep "memory\|VRAM" logs/*.log
```

---

## 重置和恢复

```bash
# 停止所有服务
./scripts/stop-model.sh all

# 清理PID文件
rm -f /tmp/*.pid

# 清理日志
rm -f logs/*.log

# 重新部署
./scripts/deploy.sh
```
