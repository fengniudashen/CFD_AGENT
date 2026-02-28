# Windows 部署指南

## 概述

本项目主要面向 Linux 环境设计，但也支持 Windows 11 部署。推荐使用 WSL2 获得最佳体验。

---

## 方案一：WSL2 部署（推荐）

### 1. 安装 WSL2

```powershell
# 以管理员身份运行 PowerShell
wsl --install -d Ubuntu-22.04

# 重启电脑后设置用户名和密码
```

### 2. 安装 CUDA（WSL2）

```bash
# WSL2中安装NVIDIA CUDA
# 1. 先在Windows中安装最新NVIDIA Driver
# 2. 在WSL2中：
wget https://developer.download.nvidia.com/compute/cuda/repos/wsl-ubuntu/x86_64/cuda-keyring_1.1-1_all.deb
sudo dpkg -i cuda-keyring_1.1-1_all.deb
sudo apt update
sudo apt install cuda-toolkit-12-4

# 验证
nvidia-smi
nvcc --version
```

### 3. 后续步骤

按照主 README.md 的 Linux 流程操作即可。

---

## 方案二：原生 Windows 部署

### 前提条件

1. **Visual Studio Build Tools 2022**
   - 安装 "C++ 桌面开发" 工作负载
   - 下载: https://visualstudio.microsoft.com/visual-cpp-build-tools/

2. **CMake** ≥ 3.14
   ```powershell
   winget install Kitware.CMake
   ```

3. **CUDA Toolkit** ≥ 12.1
   - 下载: https://developer.nvidia.com/cuda-downloads

4. **Python** 3.10-3.12
   ```powershell
   winget install Python.Python.3.11
   ```

5. **Git**
   ```powershell
   winget install Git.Git
   ```

### 编译 llama.cpp（Windows）

```powershell
# 在 Developer Command Prompt 中运行
cd llm-local-dev

# 克隆
git clone https://github.com/ggerganov/llama.cpp.git
cd llama.cpp

# 编译（CUDA版）
cmake -B build -DLLAMA_CUDA=ON -DCMAKE_BUILD_TYPE=Release
cmake --build build --config Release

# 验证
.\build\bin\Release\llama-server.exe --help
```

### 启动模型（Windows）

```powershell
# 手动启动（PowerShell）
.\llama.cpp\build\bin\Release\llama-server.exe `
    --model models\Nanbeige4.1-3B-Q4_K_M.gguf `
    --n-gpu-layers -1 `
    --ctx-size 8192 `
    --flash-attn `
    --threads 16 `
    --host 0.0.0.0 `
    --port 8080
```

### 启动 LiteLLM（Windows）

```powershell
# 创建虚拟环境
python -m venv venv
.\venv\Scripts\Activate.ps1

# 安装依赖
pip install -r requirements.txt

# 启动
litellm --config configs\litellm-router.yaml --port 8000
```

---

## Windows PowerShell 快捷脚本

### start-model.ps1

```powershell
# scripts/start-model.ps1 - Windows模型启动脚本
param(
    [Parameter(Mandatory=$true)]
    [string]$ConfigName
)

$ProjectRoot = Split-Path -Parent $PSScriptRoot
$Config = Get-Content "$ProjectRoot\configs\$ConfigName.json" | ConvertFrom-Json
$LlamaServer = "$ProjectRoot\llama.cpp\build\bin\Release\llama-server.exe"

if (-not (Test-Path $LlamaServer)) {
    Write-Error "llama-server.exe not found. Run compile-llama first."
    exit 1
}

$ModelPath = $Config.model_path -replace '\.\./', "$ProjectRoot\"
$ModelPath = $ModelPath -replace '/', '\'

Write-Host "Starting $ConfigName on port $($Config.port)..."

$args = @(
    "--model", $ModelPath,
    "--n-gpu-layers", $Config.gpu.layers,
    "--ctx-size", $Config.context.size,
    "--threads", $Config.performance.threads,
    "--batch-size", $Config.performance.batch_size,
    "--host", "0.0.0.0",
    "--port", $Config.port,
    "--metrics"
)

if ($Config.gpu.flash_attention) { $args += "--flash-attn" }
if ($Config.server.enable_webui) { $args += "--webui" }

Start-Process -FilePath $LlamaServer -ArgumentList $args -NoNewWindow
Write-Host "Model started. API: http://localhost:$($Config.port)/v1"
```

---

## 已知限制

| 特性 | Linux | Windows (原生) | WSL2 |
|------|-------|---------------|------|
| llama.cpp CUDA | ✅ | ✅ | ✅ |
| vLLM | ✅ | ❌ | ✅ |
| systemd 服务 | ✅ | ❌ | ✅ |
| Shell 脚本 | ✅ | ⚠️ (需Git Bash) | ✅ |
| 性能 | 最佳 | 良好 | 接近原生 |
| GPU直通 | N/A | 原生 | 自动 |

---

## 常见问题

### Q: Windows下GPU未被识别
```powershell
# 确认NVIDIA Driver
nvidia-smi

# 确认CUDA
nvcc --version

# 确认CMake使用正确的CUDA
cmake -B build -DLLAMA_CUDA=ON -DCMAKE_CUDA_COMPILER="C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v12.4\bin\nvcc.exe"
```

### Q: PowerShell脚本执行策略

```powershell
# 允许运行本地脚本
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
```

### Q: 路径分隔符问题

Windows使用 `\`，配置文件中使用 `/`。启动脚本已处理转换。
