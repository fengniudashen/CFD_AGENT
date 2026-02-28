# 模型选择与转换指南

## 推荐模型

### 主力日常 - Nanbeige 4.1 3B

| 版本 | 大小 | 显存占用 | 速度 | 适用场景 |
|------|------|---------|------|---------|
| Q4_K_M | 2.44 GB | ~3 GB | 60-90 t/s | 日常使用（推荐） |
| Q8_0 | ~4 GB | ~5 GB | 50-70 t/s | 深度搜索 |
| BF16 | ~6 GB | ~7 GB | 依赖引擎 | vLLM部署 |

**优势**: 速度极快，中文能力优秀，适合多轮对话和任务路由。

### 代码专用 - Qwen 3.5 27B

| 版本 | 大小 | 显存占用 | 速度 | 适用场景 |
|------|------|---------|------|---------|
| Q4_K_M | 16.74 GB | ~15 GB (35层) | 8-15 t/s | 代码生成（推荐） |

**优势**: 强代码能力，逻辑推理优秀，适合复杂编程任务。

### 兜底场景 - Qwen 3.5 35B-A3B (MoE)

| 版本 | 大小 | 显存占用 | 速度 | 适用场景 |
|------|------|---------|------|---------|
| IQ4_XS | 18.72 GB | ~14 GB (30层) | 5-10 t/s | 复杂推理 |

**优势**: MoE架构，激活参数少（3B），推理速度比同参数量密集模型快。

---

## 模型下载

### 从 HuggingFace 下载

```bash
# 安装hf工具
pip install huggingface-hub

# 下载单个文件
huggingface-cli download <repo-id> <filename> --local-dir models/

# 示例
huggingface-cli download Nanbeige/Nanbeige4.1-3B-GGUF \
  Nanbeige4.1-3B-Q4_K_M.gguf --local-dir models/
```

### 从 ModelScope 下载（国内镜像）

```bash
pip install modelscope

# Python下载
from modelscope import snapshot_download
snapshot_download('model-id', cache_dir='models/')
```

### 直接下载

```bash
cd models/
wget -O Nanbeige4.1-3B-Q4_K_M.gguf <url>
```

---

## 模型格式转换

### HuggingFace → GGUF

```bash
# 使用提供的转换脚本
./scripts/convert-to-gguf.sh \
  models/Nanbeige4.1-3B-BF16 \
  models/Nanbeige4.1-3B-Q4_K_M.gguf \
  q4_k_m
```

### 手动转换

```bash
# Step 1: 转换为F16 GGUF
cd llama.cpp
python convert-hf-to-gguf.py \
  ../models/Nanbeige4.1-3B-BF16 \
  --outfile ../models/Nanbeige4.1-3B-f16.gguf \
  --outtype f16

# Step 2: 量化
./build/bin/llama-quantize \
  ../models/Nanbeige4.1-3B-f16.gguf \
  ../models/Nanbeige4.1-3B-Q4_K_M.gguf \
  Q4_K_M
```

---

## 量化格式对比

| 格式 | 压缩比 | 质量损失 | 推荐 |
|------|--------|---------|------|
| F16 | 1x | 无 | 基准 |
| Q8_0 | 2x | 极小 | 精度优先 |
| Q6_K | 2.6x | 很小 | 高质量 |
| Q5_K_M | 3.2x | 小 | 平衡 |
| Q4_K_M | 4x | 可接受 | **推荐** |
| Q4_K_S | 4x | 稍大 | 显存紧张 |
| IQ4_XS | 4.5x | 较小 | MoE模型推荐 |
| Q3_K_M | 5x | 明显 | 不推荐 |
| Q2_K | 6x | 大 | 仅测试 |

---

## 显存估算公式

```
显存需求 ≈ 模型大小 + KV Cache大小

模型大小 = 参数量 × 每参数字节数 × GPU层占比
  - Q4: ≈ 参数量 × 0.5B
  - Q8: ≈ 参数量 × 1.0B
  - F16: ≈ 参数量 × 2.0B

KV Cache大小 ≈ 2 × 层数 × 头维度 × 上下文长度 × 缓存精度
  - Q4 cache: 约为F16的1/4
```

**RTX A4500 (20GB) 估算**:
| 模型 | 量化 | 模型大小 | 8K Cache | 64K Cache | 可用？ |
|------|------|---------|----------|----------|--------|
| 3B | Q4 | 2.4GB | 0.3GB | 2GB | ✅ |
| 3B | Q8 | 4GB | 0.5GB | 4GB | ✅ |
| 27B | Q4 | 16.7GB | 1GB | 8GB | ⚠️ 部分 |
| 35B | IQ4 | 18.7GB | 1GB | N/A | ⚠️ 部分 |

---

## 自定义模型添加

1. 将GGUF文件放入 `models/` 目录
2. 创建配置文件 `configs/your-model.json`（参考现有配置）
3. 在 `configs/litellm-router.yaml` 中添加路由
4. 使用 `./scripts/start-model.sh your-model` 启动

```json
{
  "model_name": "your-model",
  "model_path": "../models/your-model.gguf",
  "port": 8083,
  "gpu": { "layers": -1, "flash_attention": true },
  "context": { "size": 8192, "cache_k_type": "q4_0", "cache_v_type": "q4_0" },
  "performance": { "threads": 16, "batch_size": 1024, "ubatch_size": 256 },
  "sampling": { "temperature": 0.7, "top_p": 0.95, "repeat_penalty": 1.0, "min_p": 0.05 },
  "server": { "host": "0.0.0.0", "api_key": "none", "enable_webui": false, "enable_metrics": true },
  "system_prompt": "你是一个有帮助的AI助手。"
}
```
