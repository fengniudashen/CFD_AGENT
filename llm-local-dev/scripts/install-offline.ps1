# ============================================================
# install-offline.ps1
# 在离线工作站上运行，从网盘安装所有依赖
# ============================================================

$ErrorActionPreference = "Stop"

# -------------------------------------------------------
# 配置
# -------------------------------------------------------
$NetworkDrive = "\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT"
$ProjectRoot = "$NetworkDrive\llm-local-dev"
$OfflinePkgs = "$ProjectRoot\offline-packages"
$LocalInstall = "D:\llm-local-dev"        # 离线工作站本地安装目录
$ModelDir = "D:\AI_Models\curently_using_LLM"
$LlamaDir = "$LocalInstall\llama-cpp"
$CondaEnvName = "llm-dev"                # conda 虚拟环境名称（Python 3.12，匹配 torch cu126）

Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  离线工作站安装脚本" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "网盘项目:  $ProjectRoot"
Write-Host "本地目录:  $LocalInstall"
Write-Host "模型目录:  $ModelDir"
Write-Host "Conda环境: $CondaEnvName"
Write-Host ""

# -------------------------------------------------------
# 0. 前置检查
# -------------------------------------------------------
Write-Host "[0] 前置检查..." -ForegroundColor Yellow

# 检查网盘是否可访问
if (-not (Test-Path $ProjectRoot)) {
    Write-Host "  [ERR] 无法访问网盘: $ProjectRoot" -ForegroundColor Red
    exit 1
}

# 检查模型文件
$models = @(
    "$ModelDir\Nanbeige.Nanbeige4.1-3B.Q4_K_M.gguf",
    "$ModelDir\Qwen3.5-27B-Q4_K_M.gguf",
    "$ModelDir\Qwen3.5-35B-A3B-IQ4_XS.gguf"
)
foreach ($m in $models) {
    if (Test-Path $m) {
        $size = [math]::Round((Get-Item $m).Length / 1GB, 2)
        Write-Host "  [OK] 模型: $(Split-Path $m -Leaf) ($size GB)" -ForegroundColor Green
    } else {
        Write-Host "  [ERR] 模型缺失: $m" -ForegroundColor Red
    }
}

# 检查 NVIDIA Driver
try {
    $smi = nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv,noheader 2>$null
    Write-Host "  [OK] GPU: $smi" -ForegroundColor Green
} catch {
    Write-Host "  [WARN]  nvidia-smi 不可用，请确认已安装 NVIDIA 驱动" -ForegroundColor Yellow
}

Write-Host ""

# -------------------------------------------------------
# 1. 检查 conda / miniforge
# -------------------------------------------------------
Write-Host "[1] 检查 conda / miniforge..." -ForegroundColor Yellow

$condaExe = $null
# 尝试找 conda
foreach ($cmd in @("conda", "mamba")) {
    try {
        $ver = & $cmd --version 2>$null
        if ($ver) {
            $condaExe = $cmd
            Write-Host "  [OK] 找到: $ver (命令: $cmd)" -ForegroundColor Green
            break
        }
    } catch { }
}

if (-not $condaExe) {
    # 尝试常见安装路径
    $condaPaths = @(
        "C:\ProgramData\miniforge3\Scripts\conda.exe",
        "C:\ProgramData\mambaforge\Scripts\conda.exe",
        "C:\ProgramData\miniconda3\Scripts\conda.exe",
        "$env:USERPROFILE\miniforge3\Scripts\conda.exe",
        "$env:USERPROFILE\mambaforge\Scripts\conda.exe",
        "$env:USERPROFILE\miniconda3\Scripts\conda.exe",
        "$env:USERPROFILE\anaconda3\Scripts\conda.exe",
        "C:\miniforge3\Scripts\conda.exe",
        "C:\mambaforge\Scripts\conda.exe",
        "C:\miniconda3\Scripts\conda.exe",
        "D:\miniforge3\Scripts\conda.exe",
        "D:\miniconda3\Scripts\conda.exe"
    )
    foreach ($cp in $condaPaths) {
        if (Test-Path $cp) {
            $condaExe = $cp
            Write-Host "  [OK] 找到 conda: $cp" -ForegroundColor Green
            # 初始化 conda 到当前 shell（静默网络警告）
            $prevEAP = $ErrorActionPreference
            $ErrorActionPreference = "Continue"
            & $cp init powershell 2>&1 | Out-Null
            $ErrorActionPreference = $prevEAP
            break
        }
    }
}

if (-not $condaExe) {
    Write-Host "  [ERR] 未找到 conda / miniforge / miniconda" -ForegroundColor Red
    Write-Host "  请先安装 Miniforge: https://github.com/conda-forge/miniforge" -ForegroundColor Yellow
    Write-Host "  离线安装包请放到: $OfflinePkgs\python\" -ForegroundColor Yellow
    exit 1
}

# -------------------------------------------------------
# 2. 创建本地工作目录
# -------------------------------------------------------
Write-Host ""
Write-Host "[2] 创建本地工作目录..." -ForegroundColor Yellow

New-Item -ItemType Directory -Force -Path $LocalInstall | Out-Null
New-Item -ItemType Directory -Force -Path "$LocalInstall\logs" | Out-Null
Write-Host "  [OK] $LocalInstall" -ForegroundColor Green

# -------------------------------------------------------
# 3. 部署 llama.cpp
# -------------------------------------------------------
Write-Host ""
Write-Host "[3] 部署 llama.cpp..." -ForegroundColor Yellow

$llamaZips = Get-ChildItem "$OfflinePkgs\llama-cpp\*.zip" -ErrorAction SilentlyContinue
if ($llamaZips) {
    if (-not (Test-Path "$LlamaDir\llama-server.exe")) {
        New-Item -ItemType Directory -Force -Path $LlamaDir | Out-Null
        
        # 解压所有 zip（主程序 + CUDA runtime）
        foreach ($zipFile in $llamaZips) {
            Write-Host "  解压: $($zipFile.Name)..."
            Expand-Archive -Path $zipFile.FullName -DestinationPath $LlamaDir -Force
        }
        
        # 查找 llama-server.exe（可能在子目录中）
        $serverExe = Get-ChildItem -Path $LlamaDir -Recurse -Filter "llama-server.exe" | Select-Object -First 1
        if ($serverExe) {
            Write-Host "  [OK] llama-server.exe 位于: $($serverExe.FullName)" -ForegroundColor Green
            # 记录路径
            $serverExe.FullName | Out-File "$LlamaDir\SERVER_PATH.txt" -Encoding UTF8
        } else {
            # 可能叫 llama-server.exe 或 server.exe
            $anyExe = Get-ChildItem -Path $LlamaDir -Recurse -Filter "*.exe" | Select-Object -First 5
            Write-Host "  [WARN]  未找到 llama-server.exe，目录中的可执行文件:" -ForegroundColor Yellow
            $anyExe | ForEach-Object { Write-Host "    - $($_.FullName)" }
        }
    } else {
        Write-Host "  [SKIP]  已部署" -ForegroundColor Gray
    }
} else {
    Write-Host "  [ERR] 未找到 llama.cpp zip 文件" -ForegroundColor Red
    Write-Host "  请先在联网机运行 download-offline-packages.ps1" -ForegroundColor Yellow
}

# -------------------------------------------------------
# 4. 创建 conda 虚拟环境
# -------------------------------------------------------
Write-Host ""
Write-Host "[4] 创建 conda 虚拟环境 ($CondaEnvName)..." -ForegroundColor Yellow

# 检查环境是否已存在
$envList = & $condaExe env list 2>$null
if ($envList -match $CondaEnvName) {
    Write-Host "  [SKIP]  环境已存在" -ForegroundColor Gray
} else {
    # 禁用 conda 网络通知检查（离线环境必须）
    & $condaExe config --set notify_outdated_conda false 2>$null
    & $condaExe config --set report_errors false 2>$null

    Write-Host "  创建 conda 环境: $CondaEnvName (克隆 base 环境，无需网络)..."
    # 克隆 base 环境，临时关闭 Stop 模式（conda 超时警告会触发 Stop）
    $prevEAP = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    & $condaExe create --clone base -n $CondaEnvName -y --offline 2>&1 | ForEach-Object {
        # 过滤掉网络超时警告，只显示关键信息
        if ($_ -notmatch "Retry|timed out|ConnectTimeout|notices\.json|pkgs/r/") {
            Write-Host "  $_"
        }
    }
    $exitCode = $LASTEXITCODE
    $ErrorActionPreference = $prevEAP

    if ($exitCode -eq 0) {
        Write-Host "  [OK] conda 环境已创建" -ForegroundColor Green
    } else {
        Write-Host "  [ERR] 克隆 base 环境失败 (exit=$exitCode)" -ForegroundColor Red
        exit 1
    }
}

# 激活 conda 环境
Write-Host "  激活环境..."
& $condaExe activate $CondaEnvName 2>$null
# 如果 conda activate 在脚本中不生效，使用 conda run 的方式
$condaInfo = & $condaExe info --envs 2>$null
$envPath = ($condaInfo | Select-String $CondaEnvName | ForEach-Object {
    ($_ -split '\s+' | Where-Object { $_ -match '[\\/]' } | Select-Object -First 1)
})
if ($envPath -and (Test-Path "$envPath\python.exe")) {
    $env:Path = "$envPath;$envPath\Scripts;$envPath\Library\bin;" + $env:Path
    $env:CONDA_PREFIX = $envPath
    $env:CONDA_DEFAULT_ENV = $CondaEnvName
    Write-Host "  [OK] 已激活: $envPath" -ForegroundColor Green
} else {
    Write-Host "  [WARN]  请手动激活: conda activate $CondaEnvName" -ForegroundColor Yellow
    Write-Host "  然后重新运行本脚本的后续步骤" -ForegroundColor Yellow
}

# -------------------------------------------------------
# 5. 安装 pip 离线包
# -------------------------------------------------------
Write-Host ""
Write-Host "[5] 安装 pip 离线包..." -ForegroundColor Yellow

$wheelDir = "$OfflinePkgs\pip-wheels"
if (Test-Path $wheelDir) {
    $wheelCount = (Get-ChildItem "$wheelDir\*.whl" -ErrorAction SilentlyContinue).Count
    $tarCount = (Get-ChildItem "$wheelDir\*.tar.gz" -ErrorAction SilentlyContinue).Count
    Write-Host "  找到 $wheelCount 个 wheel 文件, $tarCount 个 tar.gz 文件"

    Write-Host "  [5a] 安装 PyTorch GPU..."
    # 优先找 cu126, 其次 cu124
    $torchWheel = Get-ChildItem "$wheelDir\torch-*cu126*.whl" -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $torchWheel) {
        $torchWheel = Get-ChildItem "$wheelDir\torch-*cu124*.whl" -ErrorAction SilentlyContinue | Select-Object -First 1
    }

    if ($torchWheel) {
        Write-Host "  找到 GPU wheel: $($torchWheel.Name) ($([math]::Round($torchWheel.Length/1GB,2)) GB)"
        pip install --no-index --find-links="$wheelDir" "$($torchWheel.FullName)" 2>&1 | ForEach-Object { Write-Host "  $_" }
        Write-Host "  [OK] PyTorch GPU 已安装" -ForegroundColor Green
    } else {
        # 尝试从 zip 包解压安装（来自 export-torch-wheels.ps1 的输出）
        $torchZip = Get-ChildItem "$wheelDir\torch-cu126-site-packages.zip" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($torchZip) {
            Write-Host "  找到 site-packages 压缩包，解压安装..."
            $pythonExe = (Get-Command python -ErrorAction SilentlyContinue).Source
            if ($pythonExe) {
                $sitePackages = & python -c "import site; print(site.getsitepackages()[0])" 2>$null
                if ($sitePackages -and (Test-Path $sitePackages)) {
                    Expand-Archive -Path $torchZip.FullName -DestinationPath $sitePackages -Force
                    Write-Host "  [OK] PyTorch GPU 已从 zip 解压到: $sitePackages" -ForegroundColor Green
                } else {
                    Write-Host "  [ERR] 无法确定 site-packages 路径，请手动解压 $($torchZip.FullName)" -ForegroundColor Red
                }
            }
        } else {
            Write-Host "  [WARN]  未找到 GPU PyTorch wheel，尝试安装 CPU 版本" -ForegroundColor Yellow
            pip install --no-index --find-links="$wheelDir" torch 2>&1 | ForEach-Object { Write-Host "  $_" }
        }
    }

    Write-Host "  [5b] 安装其他依赖（离线模式）..."
    pip install --no-index --find-links="$wheelDir" `
        litellm openai `
        crewai crewai-tools langchain-openai `
        llama-index llama-index-embeddings-huggingface llama-index-llms-openai `
        sentence-transformers transformers `
        fastapi uvicorn httpx pydantic `
        psutil rich python-dotenv pyyaml `
        jinja2 python-multipart `
        pytest black ruff 2>&1 | ForEach-Object { Write-Host "  $_" }

    Write-Host "  [OK] pip 包安装完成" -ForegroundColor Green
} else {
    Write-Host "  [ERR] wheel 目录不存在: $wheelDir" -ForegroundColor Red
}

# -------------------------------------------------------
# 6. 部署嵌入模型
# -------------------------------------------------------
Write-Host ""
Write-Host "[6] 部署嵌入模型..." -ForegroundColor Yellow

$embSrc = "$OfflinePkgs\embeddings\bge-small-zh-v1.5"
$embDst = "$LocalInstall\embeddings\bge-small-zh-v1.5"
if (Test-Path "$embSrc\config.json") {
    New-Item -ItemType Directory -Force -Path $embDst | Out-Null
    Copy-Item -Path "$embSrc\*" -Destination $embDst -Recurse -Force
    # 复制子目录
    if (Test-Path "$embSrc\1_Pooling") {
        New-Item -ItemType Directory -Force -Path "$embDst\1_Pooling" | Out-Null
        Copy-Item -Path "$embSrc\1_Pooling\*" -Destination "$embDst\1_Pooling" -Force
    }
    Write-Host "  [OK] 嵌入模型已部署到: $embDst" -ForegroundColor Green
} else {
    Write-Host "  [WARN]  嵌入模型文件缺失，RAG功能将不可用" -ForegroundColor Yellow
}

# -------------------------------------------------------
# 6b. 部署 NLTK 数据（LlamaIndex 文本分割需要）
# -------------------------------------------------------
Write-Host ""
Write-Host "[6b] 部署 NLTK 数据..." -ForegroundColor Yellow

$nltkSrc = "$OfflinePkgs\nltk_data"
$nltkDst = "$LocalInstall\nltk_data"
if (Test-Path $nltkSrc) {
    New-Item -ItemType Directory -Force -Path $nltkDst | Out-Null
    Copy-Item -Path "$nltkSrc\*" -Destination $nltkDst -Recurse -Force
    Write-Host "  [OK] NLTK 数据已部署到: $nltkDst" -ForegroundColor Green
    # 设置 NLTK_DATA 环境变量（当前会话生效）
    $env:NLTK_DATA = $nltkDst
    # 将 NLTK_DATA 写入系统用户环境变量（持久生效）
    [System.Environment]::SetEnvironmentVariable("NLTK_DATA", $nltkDst, "User")
    Write-Host "  [OK] 已设置 NLTK_DATA=$nltkDst" -ForegroundColor Green
    Write-Host "  数据包: tokenizers/punkt_tab, corpora/stopwords+wordnet, taggers/averaged_perceptron_tagger" -ForegroundColor Gray
} else {
    Write-Host "  [WARN]  NLTK 数据目录不存在: $nltkSrc" -ForegroundColor Yellow
    Write-Host "  LlamaIndex 文本分割功能可能报错，请在联网机运行:" -ForegroundColor Yellow
    Write-Host "  py -3 -c `"import nltk; [nltk.download(p, download_dir='...\offline-packages\nltk_data') for p in ['punkt_tab','stopwords','wordnet','averaged_perceptron_tagger']]`"" -ForegroundColor Yellow
}

# -------------------------------------------------------
# 7. 创建本地环境变量文件
# -------------------------------------------------------
Write-Host ""
Write-Host "[7] 创建环境变量文件..." -ForegroundColor Yellow

$envContent = @"
# 本地 LLM 开发环境配置
# 离线工作站专用

# 项目路径
PROJECT_ROOT=$LocalInstall
NETWORK_PROJECT=$ProjectRoot

# 模型路径
MODEL_DIR=$ModelDir
NANBEIGE_MODEL=$ModelDir\Nanbeige.Nanbeige4.1-3B.Q4_K_M.gguf
QWEN_27B_MODEL=$ModelDir\Qwen3.5-27B-Q4_K_M.gguf
QWEN_35B_MODEL=$ModelDir\Qwen3.5-35B-A3B-IQ4_XS.gguf

# llama.cpp
LLAMA_SERVER=$LlamaDir\llama-server.exe

# 嵌入模型
EMBEDDING_MODEL=$LocalInstall\embeddings\bge-small-zh-v1.5

# NLTK 离线数据（LlamaIndex 文本分割）
NLTK_DATA=$LocalInstall\nltk_data

# LiteLLM
LITELLM_MASTER_KEY=local-dev-key
LITELLM_CONFIG=$ProjectRoot\configs\litellm-router.yaml

# API 端口
NANBEIGE_PORT=8080
QWEN_27B_PORT=8081
QWEN_35B_PORT=8082
LITELLM_PORT=8000

# OpenAI 兼容配置（供 Agent 使用）
OPENAI_API_BASE=http://127.0.0.1:8000/v1
OPENAI_API_KEY=local-dev-key
"@

$envContent | Out-File "$LocalInstall\.env" -Encoding UTF8
# 同步到网盘项目
$envContent | Out-File "$ProjectRoot\.env" -Encoding UTF8
Write-Host "  [OK] .env 已创建" -ForegroundColor Green

# -------------------------------------------------------
# 验证安装
# -------------------------------------------------------
Write-Host ""
Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  安装验证" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan

Write-Host ""
Write-Host "Python:" -ForegroundColor White
python --version

Write-Host ""
Write-Host "关键库版本:" -ForegroundColor White
python -c "
try:
    import litellm; print(f'  litellm:    {litellm.__version__}')
except: print('  litellm:    [ERR] 未安装')
try:
    import openai; print(f'  openai:     {openai.__version__}')
except: print('  openai:     [ERR] 未安装')
try:
    import crewai; print(f'  crewai:     {crewai.__version__}')
except: print('  crewai:     [ERR] 未安装')
try:
    import llama_index; print(f'  llama_index:{llama_index.__version__}')
except: print('  llama_index:[ERR] 未安装')
try:
    import fastapi; print(f'  fastapi:    {fastapi.__version__}')
except: print('  fastapi:    [ERR] 未安装')
try:
    import torch; print(f'  torch:      {torch.__version__} (CUDA: {torch.version.cuda}, GPU: {torch.cuda.is_available()})')
except: print('  torch:      [ERR] 未安装')
try:
    import sentence_transformers; print(f'  s-trans:    {sentence_transformers.__version__}')
except: print('  s-trans:    [ERR] 未安装')
"

Write-Host ""
$serverExe = Get-ChildItem -Path $LlamaDir -Recurse -Filter "llama-server.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
if ($serverExe) {
    Write-Host "llama-server: [OK] $($serverExe.FullName)" -ForegroundColor Green
} else {
    Write-Host "llama-server: [ERR] 未找到" -ForegroundColor Red
}

Write-Host ""
Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  安装完成！" -ForegroundColor Green
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "下一步操作:"
Write-Host "  1. 启动模型:  .\start-services.ps1 -Model nanbeige"
Write-Host "  2. 启动路由:  .\start-services.ps1 -LiteLLM"
Write-Host "  3. 测试API:   python $ProjectRoot\examples\python-client.py"
Write-Host ""
