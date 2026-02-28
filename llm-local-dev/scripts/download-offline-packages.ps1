# ============================================================
# download-offline-packages.ps1
# 在联网笔记本上运行，下载所有离线安装所需文件到网盘
# ============================================================

$ErrorActionPreference = "Continue"

$ProjectRoot = "\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT\llm-local-dev"
$OfflinePkgs = "$ProjectRoot\offline-packages"

Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  离线包下载脚本 - 联网笔记本端" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""

# -------------------------------------------------------
# 1. 下载 Python 3.11 安装程序
# -------------------------------------------------------
Write-Host "[1/5] 下载 Python 3.11 安装程序..." -ForegroundColor Yellow
$pythonUrl = "https://www.python.org/ftp/python/3.11.9/python-3.11.9-amd64.exe"
$pythonDest = "$OfflinePkgs\python\python-3.11.9-amd64.exe"

if (-not (Test-Path $pythonDest)) {
    Write-Host "  下载: $pythonUrl"
    try {
        Invoke-WebRequest -Uri $pythonUrl -OutFile $pythonDest -UseBasicParsing
        Write-Host "  ✅ Python 安装程序下载完成" -ForegroundColor Green
    } catch {
        Write-Host "  ❌ 下载失败: $_" -ForegroundColor Red
    }
} else {
    Write-Host "  ⏭️  已存在，跳过" -ForegroundColor Gray
}

# -------------------------------------------------------
# 2. 下载 llama.cpp 预编译 Windows CUDA 版
# -------------------------------------------------------
Write-Host ""
Write-Host "[2/5] 下载 llama.cpp 预编译二进制..." -ForegroundColor Yellow

# 获取最新 release
$llamaDir = "$OfflinePkgs\llama-cpp"
try {
    Write-Host "  查询 GitHub 最新 release..."
    $release = Invoke-RestMethod -Uri "https://api.github.com/repos/ggerganov/llama.cpp/releases/latest" -UseBasicParsing
    $tag = $release.tag_name
    Write-Host "  最新版本: $tag"

    # 查找 CUDA 12 Windows x64 版本
    $cudaAsset = $release.assets | Where-Object { $_.name -match "win.*cuda.*cu12.*x64" -or $_.name -match "win.*x64.*cuda.*cu12" } | Select-Object -First 1
    
    if (-not $cudaAsset) {
        # 备选：查找任何 Windows CUDA 版本
        $cudaAsset = $release.assets | Where-Object { $_.name -match "win" -and $_.name -match "cuda" } | Select-Object -First 1
    }

    if (-not $cudaAsset) {
        # 再备选：列出所有 Windows asset
        Write-Host "  可用的 Windows 资产:" -ForegroundColor Yellow
        $release.assets | Where-Object { $_.name -match "win" } | ForEach-Object { Write-Host "    - $($_.name)" }
        $cudaAsset = $release.assets | Where-Object { $_.name -match "win" } | Select-Object -First 1
    }

    if ($cudaAsset) {
        $llamaDest = "$llamaDir\$($cudaAsset.name)"
        if (-not (Test-Path $llamaDest)) {
            Write-Host "  下载: $($cudaAsset.name) ($([math]::Round($cudaAsset.size / 1MB, 1)) MB)"
            Invoke-WebRequest -Uri $cudaAsset.browser_download_url -OutFile $llamaDest -UseBasicParsing
            Write-Host "  ✅ llama.cpp 下载完成" -ForegroundColor Green
        } else {
            Write-Host "  ⏭️  已存在，跳过" -ForegroundColor Gray
        }
        
        # 记录版本信息
        "$tag`n$($cudaAsset.name)" | Out-File "$llamaDir\VERSION.txt" -Encoding UTF8
    } else {
        Write-Host "  ❌ 未找到合适的 Windows 版本" -ForegroundColor Red
        Write-Host "  请手动从 https://github.com/ggerganov/llama.cpp/releases 下载" -ForegroundColor Yellow
    }
} catch {
    Write-Host "  ❌ GitHub API 请求失败: $_" -ForegroundColor Red
    Write-Host "  请手动从 https://github.com/ggerganov/llama.cpp/releases 下载" -ForegroundColor Yellow
}

# -------------------------------------------------------
# 3. 下载 pip wheel 包 (核心依赖)
# -------------------------------------------------------
Write-Host ""
Write-Host "[3/5] 下载 pip wheel 包 (核心)..." -ForegroundColor Yellow
$wheelDir = "$OfflinePkgs\pip-wheels"
$reqFile = "$OfflinePkgs\requirements-offline.txt"

# 先下载不含 torch 的依赖（避免 torch 体积过大影响速度）
$reqNoTorch = "$OfflinePkgs\requirements-no-torch.txt"

# 创建不含 torch 行的 requirements
Get-Content $reqFile | Where-Object { $_ -notmatch "^torch" -and $_ -notmatch "^numpy" } | Set-Content $reqNoTorch

Write-Host "  下载非 PyTorch 依赖的 wheel..."
try {
    py -3 -m pip download `
        --dest "$wheelDir" `
        --platform win_amd64 `
        --python-version 3.11 `
        --implementation cp `
        --abi cp311 `
        --only-binary=:all: `
        -r $reqNoTorch 2>&1 | ForEach-Object { Write-Host "  $_" }

    # 同时下载纯 Python 包（不限平台）
    py -3 -m pip download `
        --dest "$wheelDir" `
        --no-binary=:none: `
        --python-version 3.11 `
        -r $reqNoTorch 2>&1 | ForEach-Object { Write-Host "  $_" }
    
    Write-Host "  ✅ 核心依赖 wheel 下载完成" -ForegroundColor Green
} catch {
    Write-Host "  ⚠️  部分包下载可能失败: $_" -ForegroundColor Yellow
}

# -------------------------------------------------------
# 4. 下载 PyTorch (CPU 版，避免过大)
# -------------------------------------------------------
Write-Host ""
Write-Host "[4/5] 下载 PyTorch (CPU版，用于 sentence-transformers)..." -ForegroundColor Yellow
try {
    py -3 -m pip download `
        --dest "$wheelDir" `
        --platform win_amd64 `
        --python-version 3.11 `
        --implementation cp `
        --abi cp311 `
        --only-binary=:all: `
        --index-url https://download.pytorch.org/whl/cpu `
        torch torchvision 2>&1 | ForEach-Object { Write-Host "  $_" }
    Write-Host "  ✅ PyTorch CPU 版下载完成" -ForegroundColor Green
} catch {
    Write-Host "  ⚠️  PyTorch 下载失败: $_" -ForegroundColor Yellow
    Write-Host "  在离线机上可手动安装: pip install torch --index-url https://download.pytorch.org/whl/cpu" -ForegroundColor Yellow
}

# -------------------------------------------------------
# 5. 下载嵌入模型 (BGE-small-zh)
# -------------------------------------------------------
Write-Host ""
Write-Host "[5/5] 下载嵌入模型 (BAAI/bge-small-zh-v1.5)..." -ForegroundColor Yellow
$embDir = "$OfflinePkgs\embeddings\bge-small-zh-v1.5"

if (-not (Test-Path "$embDir\config.json")) {
    New-Item -ItemType Directory -Force -Path $embDir | Out-Null
    
    $baseUrl = "https://huggingface.co/BAAI/bge-small-zh-v1.5/resolve/main"
    $files = @(
        "config.json",
        "tokenizer.json",
        "tokenizer_config.json",
        "special_tokens_map.json",
        "vocab.txt",
        "model.safetensors",
        "modules.json",
        "sentence_bert_config.json"
    )

    foreach ($f in $files) {
        $dest = "$embDir\$f"
        if (-not (Test-Path $dest)) {
            try {
                Write-Host "  下载: $f"
                Invoke-WebRequest -Uri "$baseUrl/$f" -OutFile $dest -UseBasicParsing
            } catch {
                Write-Host "  ⚠️  $f 下载失败: $_" -ForegroundColor Yellow
            }
        }
    }
    
    # 下载 1_Pooling 配置
    $poolDir = "$embDir\1_Pooling"
    New-Item -ItemType Directory -Force -Path $poolDir | Out-Null
    try {
        Invoke-WebRequest -Uri "$baseUrl/1_Pooling/config.json" -OutFile "$poolDir\config.json" -UseBasicParsing
    } catch {
        Write-Host "  ⚠️  1_Pooling/config.json 下载失败" -ForegroundColor Yellow
    }
    
    Write-Host "  ✅ 嵌入模型下载完成" -ForegroundColor Green
} else {
    Write-Host "  ⏭️  已存在，跳过" -ForegroundColor Gray
}

# -------------------------------------------------------
# 完成
# -------------------------------------------------------
Write-Host ""
Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  下载完成！" -ForegroundColor Green
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "离线包位置: $OfflinePkgs"
Write-Host ""
Write-Host "文件清单:"
Get-ChildItem -Recurse $OfflinePkgs -File | ForEach-Object {
    $rel = $_.FullName.Replace($OfflinePkgs, "")
    Write-Host "  $rel ($([math]::Round($_.Length / 1MB, 2)) MB)"
}

$totalSize = (Get-ChildItem -Recurse $OfflinePkgs -File | Measure-Object -Property Length -Sum).Sum / 1GB
Write-Host ""
Write-Host "总大小: $([math]::Round($totalSize, 2)) GB" -ForegroundColor Cyan
