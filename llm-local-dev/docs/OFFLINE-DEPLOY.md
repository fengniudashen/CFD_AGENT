# 离线工作站部署指南

> 本文档指导在**完全离线**的 Windows 工作站上部署整套 LLM + Agent 开发环境。
> **最后验证**: 2026-02-28 | 状态: [OK] 全量安装通过

---

## 硬件 / 软件前提

| 组件 | 要求 | 本机实测值 |
|------|------|-----------|
| 操作系统 | Windows 10/11 x64 | Windows 11 |
| GPU | NVIDIA RTX, 驱动 ≥ 560.x | RTX A4500 20GB, Driver 581.42 |
| 系统内存 | ≥ 32GB 推荐 | 128GB DDR5 |
| 网盘访问 | `\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT` | [OK] |
| Miniforge (conda) | 必须已安装 | `C:\ProgramData\miniforge3` |
| 模型文件 | `D:\AI_Models\curently_using_LLM\` 下 3 个 GGUF | [OK] |

> **注意**: 使用 **conda (miniforge)** 管理 Python 环境，不支持 venv 安装方式。

---

## 已验证的环境依赖

### Python 运行时

| 项目 | 版本 |
|------|------|
| Python | 3.12（conda env: `llm-dev`） |
| PyTorch | 2.9.0+cu126（从离线机导出 zip 安装） |
| CUDA Toolkit | cu126（随 torch zip 分发，无需单独安装） |

### 核心包版本（2026-02-28 实测）

| 包 | 版本 | 用途 |
|----|------|------|
| litellm | 1.81.16 | OpenAI 兼容 API 路由 |
| openai | 2.24.0 | OpenAI SDK |
| crewai | 1.10.0 | 多 Agent 框架 |
| crewai-tools | 1.10.0 | Agent 工具集 |
| llama-index | 0.14.15 | RAG 框架 |
| llama-index-core | 0.14.15 | LlamaIndex 核心 |
| transformers | 5.2.0 | HuggingFace 模型库 |
| sentence-transformers | 5.2.3 | 嵌入模型推理 |
| tokenizers | 0.22.2 | 分词器 |
| torch | 2.9.0 | 深度学习框架 (cu126) |
| fastapi | 0.133.1 | Web 框架 |
| uvicorn | 0.41.0 | ASGI 服务器 |
| pydantic | 2.11.10 | 数据验证 |
| chromadb | 1.1.1 | 向量数据库 |
| lancedb | 0.29.2 | 向量数据库 |
| numpy | 2.4.2 | 数值计算 |
| pandas | 2.2.3 | 数据处理 |
| scikit-learn | 1.8.0 | 机器学习 |
| tiktoken | 0.8.0 | Token 计数 |
| regex | 2026.1.15 | 正则（crewai 依赖固定版本） |
| onnxruntime | 1.24.2 | ONNX 推理 |

完整依赖列表见 [requirements.txt](../requirements.txt)。

---

## 安装步骤（稳妥方法）

### 前置检查

```powershell
# 1. 确认 GPU 驱动
nvidia-smi

# 2. 确认 conda 可用
C:\ProgramData\miniforge3\Scripts\conda.exe --version

# 3. 确认模型文件存在
Get-ChildItem "D:\AI_Models\curently_using_LLM\" | Select-Object Name, Length
```

---

### 步骤 1：设置 PowerShell 执行策略

```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
```

---

### 步骤 2：创建 conda 环境

```powershell
# 使用 Python 3.12（必须，匹配 cp312 wheel）
C:\ProgramData\miniforge3\Scripts\conda.exe create -n llm-dev python=3.12 -y

# 激活环境
C:\ProgramData\miniforge3\Scripts\conda.exe activate llm-dev
# 或：conda run -n llm-dev ...
```

---

### 步骤 3：导出并安装 PyTorch (cu126)

PyTorch 通过 zip 包离线安装（不走 pip，避免依赖链污染）：

```powershell
# 在离线工作站已有 torch 的 venv 中导出（联网机不需要此步骤）
# 如果已有 torch-cu126-site-packages.zip，跳到下面的解压步骤

# 3a. 运行导出脚本（在离线机有 torch 的 Python 环境中）
powershell -ExecutionPolicy Bypass -File "Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\scripts\export-torch-wheels.ps1"
# 输出到 offline-packages\pip-wheels\torch-cu126-site-packages.zip

# 3b. 解压 torch 到 conda 环境的 site-packages
$sitePackages = "C:\ProgramData\miniforge3\envs\llm-dev\Lib\site-packages"
Expand-Archive "Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\offline-packages\pip-wheels\torch-cu126-site-packages.zip" -DestinationPath $sitePackages -Force
```

---

### 步骤 4：分批安装所有 pip 依赖

使用 `resume-offline.ps1` 脚本，**分批安装 + 每批 import 验证**，失败即停：

```powershell
# 确保当前在 conda llm-dev 环境中
C:\ProgramData\miniforge3\Scripts\conda.exe activate llm-dev

# 运行续跑安装脚本
powershell -ExecutionPolicy Bypass -File "Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\scripts\resume-offline.ps1"
```

脚本自动按以下批次安装，每批安装后验证 import：

| 批次 | 包含内容 | 验证 |
|------|---------|------|
| 5b-core | litellm, openai, fastapi, uvicorn, pydantic, httpx... | litellm, openai, fastapi |
| 5c-crewai | crewai, crewai-tools | crewai |
| 5d-llamaindex | llama-index-core, llama-index... | llama_index |
| 5e-transformers-main | transformers, sentence-transformers (`--no-deps`) | sentence_transformers |
| 5f-transformers-deps | tokenizers, safetensors, huggingface-hub... | tokenizers |
| 5g-devtools | ruff, black, pytest, chromadb, lancedb... | chromadb |

> **重要事项**：
> - `transformers` / `sentence-transformers` 必须用 `--no-deps` 安装（torch 由 zip 安装，pip 不感知）
> - `regex` 版本必须为 `2026.1.15`（crewai 约束），wheel 文件名需含 `cp312` 或 `abi3`
> - `typer-slim` 必须可用（transformers 5.2.x 依赖）

---

### 步骤 5：部署 llama.cpp

```powershell
$dest = "D:\llm-local-dev\llama-cpp"
New-Item -ItemType Directory -Path $dest -Force

# 解压预编译二进制（CUDA 12.4）
Expand-Archive "Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\offline-packages\llama-cpp\llama-b8170-bin-win-cuda-12.4-x64.zip" -DestinationPath $dest -Force
Expand-Archive "Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\offline-packages\llama-cpp\cudart-llama-bin-win-cuda-12.4-x64.zip" -DestinationPath $dest -Force

# 验证
& "$dest\llama-server.exe" --version
```

---

### 步骤 6：部署嵌入模型 + NLTK 数据

```powershell
$embDest = "D:\llm-local-dev\embeddings\bge-small-zh-v1.5"
New-Item -ItemType Directory -Path $embDest -Force
Copy-Item "Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\offline-packages\embeddings\bge-small-zh-v1.5\*" -Destination $embDest -Recurse -Force

# NLTK 数据
$nltkDest = "D:\llm-local-dev\nltk_data"
New-Item -ItemType Directory -Path $nltkDest -Force
Copy-Item "Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\offline-packages\nltk_data\*" -Destination $nltkDest -Recurse -Force

# 设置环境变量
[System.Environment]::SetEnvironmentVariable("NLTK_DATA", $nltkDest, "User")
```

---

### 步骤 7：生成本地 .env 配置

```powershell
$envContent = @"
# LLM 服务地址
NANBEIGE_URL=http://127.0.0.1:8080
QWEN27B_URL=http://127.0.0.1:8081
LITELLM_URL=http://127.0.0.1:8000
LITELLM_KEY=local-dev-key

# 模型路径
MODEL_BASE=D:\AI_Models\curently_using_LLM
LLAMA_CPP_PATH=D:\llm-local-dev\llama-cpp

# 嵌入模型
EMBED_MODEL_PATH=D:\llm-local-dev\embeddings\bge-small-zh-v1.5

# NLTK
NLTK_DATA=D:\llm-local-dev\nltk_data
"@

$envContent | Out-File -FilePath "D:\llm-local-dev\.env" -Encoding UTF8
```

---

### 步骤 8：验证全量安装

```powershell
# 激活环境
C:\ProgramData\miniforge3\Scripts\conda.exe activate llm-dev

# 验证所有关键包
python -c "import litellm; import openai; import crewai; import llama_index; import fastapi; import torch; import sentence_transformers; print('ALL OK')"

# 检查 torch GPU
python -c "import torch; print('CUDA:', torch.cuda.is_available(), '|', torch.cuda.get_device_name(0))"

# pip 一致性检查
pip check
```

---

## 启动服务

```powershell
$scripts = "Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\scripts"

# 启动 Nanbeige-3B + LiteLLM（日常使用，110 t/s）
powershell -ExecutionPolicy Bypass -File "$scripts\start-services.ps1" -Model nanbeige -LiteLLM

# 启动 Qwen-27B + LiteLLM（复杂代码/深度分析，~20 t/s）
powershell -ExecutionPolicy Bypass -File "$scripts\start-services.ps1" -Model qwen27b -LiteLLM

# 查看服务状态
powershell -ExecutionPolicy Bypass -File "$scripts\start-services.ps1" -Status

# 停止所有服务
powershell -ExecutionPolicy Bypass -File "$scripts\start-services.ps1" -StopAll
```

---

## 验证 API

```powershell
# 模型列表
curl http://127.0.0.1:8000/v1/models -H "Authorization: Bearer local-dev-key"

# 推理测试
curl http://127.0.0.1:8000/v1/chat/completions `
  -H "Content-Type: application/json" `
  -H "Authorization: Bearer local-dev-key" `
  -d '{"model":"nanbeige-3b-fast","messages":[{"role":"user","content":"你好"}]}'
```

---

## 端口分配

| 服务 | 端口 | 速度 | 说明 |
|------|------|------|------|
| Nanbeige-3B (llama-server) | 8080 | 110 t/s | 主力，ctx=256k，全 GPU，含 WebUI |
| Qwen-27B (llama-server) | 8081 | ~20 t/s | 代码/分析，ctx=32768，全 GPU，含 WebUI |
| Qwen-35B (llama-server) | 8082 | 放弃 | 显存不足 KV Cache，不启用 |
| LiteLLM Router | 8000 | — | 统一 OpenAI API 入口 |

---

## Agent 使用

```powershell
# 激活环境
C:\ProgramData\miniforge3\Scripts\conda.exe activate llm-dev

# CrewAI 多智能体
python "Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\agents\crewai\crew_example.py"

# LlamaIndex RAG 文档问答
python "Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\agents\llamaindex\rag_example.py"

# MiroFlow 深度搜索
python "Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\agents\miroflow\deep_search.py"
```

---

## 模型路径映射

| 配置名 | 模型文件 | 大小 |
|--------|---------|------|
| nanbeige-3b-fast | `D:\AI_Models\curently_using_LLM\Nanbeige.Nanbeige4.1-3B.Q4_K_M.gguf` | ~2.4GB |
| qwen-27b-code | `D:\AI_Models\curently_using_LLM\Qwen3.5-27B-Q4_K_M.gguf` | ~16.7GB |
| qwen-35b-fallback | `D:\AI_Models\curently_using_LLM\Qwen3.5-35B-A3B-IQ4_XS.gguf` | ~18.7GB（不启用） |

---

## 故障排查

### GPU 未被识别

```powershell
nvidia-smi           # 应显示 RTX A4500, Driver 581.42
python -c "import torch; print(torch.cuda.is_available())"
```

### conda 环境找不到

```powershell
# 确认 conda 安装路径
Test-Path "C:\ProgramData\miniforge3\Scripts\conda.exe"
C:\ProgramData\miniforge3\Scripts\conda.exe env list
```

### 端口被占用

```powershell
Get-NetTCPConnection -LocalPort 8080,8081,8000 -ErrorAction SilentlyContinue | Format-Table
```

### 模型加载失败

```powershell
Get-Content D:\llm-local-dev\logs\nanbeige.log -Tail 50
```

### pip 依赖冲突

```powershell
# 检查冲突
pip check

# 重新安装某个包（离线）
pip install --no-index --find-links="Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\offline-packages\pip-wheels" <package-name>
```

### resume-offline.ps1 在某批次失败

1. 查看具体报错，找到失败的包名
2. 确认 `offline-packages\pip-wheels\` 中存在该包的 `cp312-win_amd64` wheel
3. 如缺失，在联网机运行 `scripts\download-cp312-wheels.ps1` 补充下载
4. 重新运行 `resume-offline.ps1`（已安装的批次会跳过）
