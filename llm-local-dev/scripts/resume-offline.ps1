# ============================================================
# resume-offline.ps1
# install-offline.ps1 的续跑版本：只执行步骤 5-7
# 用于 conda 环境已创建后，直接安装 pip 包
# 用法: .\resume-offline.ps1
# ============================================================

$ErrorActionPreference = "Continue"

# -------------------------------------------------------
# 配置（与 install-offline.ps1 保持一致）
# -------------------------------------------------------
$NetworkDrive = "\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT"
$ProjectRoot = "$NetworkDrive\llm-local-dev"
$OfflinePkgs = "$ProjectRoot\offline-packages"
$LocalInstall = "D:\llm-local-dev"
$ModelDir = "D:\AI_Models\curently_using_LLM"
$LlamaDir = "$LocalInstall\llama-cpp"
$CondaEnvName = "llm-dev"

Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  离线安装续跑（步骤 5-7）" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""

# -------------------------------------------------------
# 确保 conda 路径可用
# -------------------------------------------------------
$condaExe = "C:\ProgramData\miniforge3\Scripts\conda.exe"
if (-not (Test-Path $condaExe)) {
    Write-Host "[ERR] 未找到 conda: $condaExe" -ForegroundColor Red
    exit 1
}

# -------------------------------------------------------
# 激活 conda 环境，将 llm-dev 的 Python 加入 PATH
# -------------------------------------------------------
Write-Host "[4-续] 激活 conda 环境 ($CondaEnvName)..." -ForegroundColor Yellow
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
    Write-Host "  [ERR] 无法找到 llm-dev 环境路径，请确认已运行 install-offline.ps1 步骤4" -ForegroundColor Red
    exit 1
}

Write-Host "  Python: $(& python --version 2>&1)"
Write-Host ""

function Test-WheelPattern {
    param(
        [string]$WheelDir,
        [string]$Pattern,
        [string]$Label,
        [switch]$Required
    )
    $hit = Get-ChildItem -Path (Join-Path $WheelDir $Pattern) -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($hit) {
        Write-Host "    [OK] $Label -> $($hit.Name)" -ForegroundColor Green
        return $true
    }
    if ($Required) {
        Write-Host "    [ERR] 缺失: $Label ($Pattern)" -ForegroundColor Red
    } else {
        Write-Host "    [WARN] 缺失: $Label ($Pattern)" -ForegroundColor Yellow
    }
    return $false
}

function Test-AnyWheelPattern {
    param(
        [string]$WheelDir,
        [string[]]$Patterns,
        [string]$Label,
        [switch]$Required
    )

    foreach ($p in $Patterns) {
        $hit = Get-ChildItem -Path (Join-Path $WheelDir $p) -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($hit) {
            Write-Host "    [OK] $Label -> $($hit.Name)" -ForegroundColor Green
            return $true
        }
    }

    if ($Required) {
        Write-Host "    [ERR] 缺失: $Label ($($Patterns -join ' | '))" -ForegroundColor Red
    } else {
        Write-Host "    [WARN] 缺失: $Label ($($Patterns -join ' | '))" -ForegroundColor Yellow
    }
    return $false
}

function Invoke-InstallBatch {
    param(
        [string]$Name,
        [string[]]$Packages,
        [string[]]$VerifyModules,
        [string]$WheelDir,
        [switch]$NoDeps
    )

    Write-Host ""
    Write-Host "  [$Name] 安装..." -ForegroundColor Yellow
    $installOut = $null
    if ($NoDeps) {
        $installOut = & pip install --no-index --find-links="$WheelDir" --no-deps @Packages 2>&1
    } else {
        $installOut = & pip install --no-index --find-links="$WheelDir" @Packages 2>&1
    }

    $hadResolverWarning = $false
    foreach ($line in $installOut) {
        if ("$line" -match "pip's dependency resolver does not currently take into account") {
            $hadResolverWarning = $true
        }
        Write-Host "    $line"
    }

    if ($LASTEXITCODE -ne 0) {
        Write-Host "    [ERR] 批次安装失败: $Name (exit=$LASTEXITCODE)" -ForegroundColor Red
        return $false
    }

    if ($hadResolverWarning) {
        Write-Host "    [WARN] 检测到 pip 依赖解析冲突提示（元数据级），当前批次已完成，稍后会执行统一兼容性检查。" -ForegroundColor Yellow
    }

    if ($VerifyModules -and $VerifyModules.Count -gt 0) {
        $verifyArg = ($VerifyModules -join ",")
        & python -c "import importlib,sys;mods=sys.argv[1].split(',');bad=[]
for m in mods:
    try:
        importlib.import_module(m)
    except Exception as e:
        bad.append((m,str(e)))
if bad:
    print('BATCH_VERIFY_FAIL')
    [print(f'{m}: {err}') for m,err in bad]
    raise SystemExit(1)
print('BATCH_VERIFY_OK')" $verifyArg 2>&1 | ForEach-Object { Write-Host "    $_" }

        if ($LASTEXITCODE -ne 0) {
            Write-Host "    [ERR] 批次验证失败: $Name" -ForegroundColor Red
            return $false
        }
    }

    Write-Host "    [OK] 批次完成: $Name" -ForegroundColor Green
    return $true
}

# -------------------------------------------------------
# 5. 安装 pip 离线包
# -------------------------------------------------------
Write-Host "[5] 安装 pip 离线包..." -ForegroundColor Yellow

$wheelDir = "$OfflinePkgs\pip-wheels"
if (Test-Path $wheelDir) {
    $wheelCount = (Get-ChildItem "$wheelDir\*.whl" -ErrorAction SilentlyContinue).Count
    Write-Host "  找到 $wheelCount 个 wheel 文件"

    Write-Host ""
    Write-Host "  [5-pre] 预检查关键 wheel..." -ForegroundColor Yellow
    $preOk = $true
    $preOk = (Test-WheelPattern -WheelDir $wheelDir -Pattern "crewai-*.whl" -Label "crewai" -Required) -and $preOk
    $preOk = (Test-AnyWheelPattern -WheelDir $wheelDir -Patterns @("regex-2026.1*-cp312-*.whl","regex-2026.1*-cp3*-abi3-*.whl") -Label "regex~=2026.1.15 (需 cp312/abi3)" -Required) -and $preOk
    $preOk = (Test-WheelPattern -WheelDir $wheelDir -Pattern "transformers-*.whl" -Label "transformers" -Required) -and $preOk
    $preOk = (Test-WheelPattern -WheelDir $wheelDir -Pattern "sentence_transformers-*.whl" -Label "sentence-transformers" -Required) -and $preOk
    $preOk = (Test-WheelPattern -WheelDir $wheelDir -Pattern "typer_slim-*.whl" -Label "typer-slim" -Required) -and $preOk
    if (-not $preOk) {
        Write-Host "  [ERR] 关键 wheel 不完整，已停止安装。请先在联网机补齐缺失包。" -ForegroundColor Red
        exit 1
    }

    Write-Host "  [5a] 安装 PyTorch GPU..."
    $torchWheel = Get-ChildItem "$wheelDir\torch-*cu126*.whl" -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $torchWheel) {
        $torchWheel = Get-ChildItem "$wheelDir\torch-*cu124*.whl" -ErrorAction SilentlyContinue | Select-Object -First 1
    }
    if (-not $torchWheel) {
        $torchWheel = Get-ChildItem "$wheelDir\torch-2.*-cp312-*.whl" -ErrorAction SilentlyContinue | Select-Object -First 1
    }

    if ($torchWheel) {
        Write-Host "  找到 GPU wheel: $($torchWheel.Name) ($([math]::Round($torchWheel.Length/1GB,2)) GB)"
        pip install --no-index --find-links="$wheelDir" "$($torchWheel.FullName)" 2>&1 | ForEach-Object { Write-Host "  $_" }
        Write-Host "  [OK] PyTorch GPU 已安装" -ForegroundColor Green
    } else {
        $torchZip = Get-ChildItem "$wheelDir\torch-cu126-site-packages.zip" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($torchZip) {
            Write-Host "  找到 site-packages 压缩包，解压安装..."
            $sitePackages = & python -c "import site; print(site.getsitepackages()[0])" 2>$null
            if ($sitePackages -and (Test-Path $sitePackages)) {
                Expand-Archive -Path $torchZip.FullName -DestinationPath $sitePackages -Force
                $nestedSite = Join-Path $sitePackages "site-packages"
                if (Test-Path $nestedSite) {
                    Write-Host "  检测到嵌套目录: $nestedSite，正在扁平化..."
                    Get-ChildItem -Path $nestedSite -Force | ForEach-Object {
                        Move-Item -Path $_.FullName -Destination $sitePackages -Force
                    }
                    Remove-Item -Path $nestedSite -Recurse -Force
                }
                Write-Host "  [OK] PyTorch GPU 已从 zip 解压到: $sitePackages" -ForegroundColor Green
            } else {
                Write-Host "  [ERR] 无法确定 site-packages 路径" -ForegroundColor Red
            }
        } else {
            Write-Host "  [WARN] 未找到 GPU PyTorch wheel，安装 CPU 版本" -ForegroundColor Yellow
            pip install --no-index --find-links="$wheelDir" torch 2>&1 | ForEach-Object { Write-Host "  $_" }
        }
    }

    & python -c "import torch; print(torch.__version__)" 2>&1 | ForEach-Object { Write-Host "  $_" }
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  [ERR] PyTorch 导入失败，请检查 torch zip 内容是否包含 torch 目录和依赖" -ForegroundColor Red
        exit 1
    }
    Write-Host "  [OK] PyTorch 导入验证通过" -ForegroundColor Green

    Write-Host ""
    $allOk = $true
    $allOk = (Invoke-InstallBatch -Name "5b-core" -Packages @(
        "pydantic","litellm","openai","fastapi","uvicorn","httpx",
        "psutil","rich","python-dotenv","pyyaml","jinja2","python-multipart"
    ) -VerifyModules @("pydantic","litellm","openai","fastapi","httpx") -WheelDir $wheelDir) -and $allOk

    if ($allOk) {
        $allOk = (Invoke-InstallBatch -Name "5c-crewai" -Packages @(
            "regex~=2026.1.15","crewai","crewai-tools","langchain-openai"
        ) -VerifyModules @("crewai") -WheelDir $wheelDir) -and $allOk
    }

    if ($allOk) {
        $allOk = (Invoke-InstallBatch -Name "5d-llamaindex" -Packages @(
            "llama-index","llama-index-embeddings-huggingface","llama-index-llms-openai"
        ) -VerifyModules @("llama_index") -WheelDir $wheelDir) -and $allOk
    }

    if ($allOk) {
        $allOk = (Invoke-InstallBatch -Name "5e-transformers-main" -Packages @(
            "transformers","sentence-transformers"
        ) -VerifyModules @("transformers","sentence_transformers") -WheelDir $wheelDir -NoDeps) -and $allOk
    }

    if ($allOk) {
        $allOk = (Invoke-InstallBatch -Name "5f-transformers-deps" -Packages @(
            "huggingface_hub","safetensors","tokenizers","filelock","packaging",
            "scikit-learn","pillow","tqdm","joblib","scipy","regex~=2026.1.15","typer-slim"
        ) -VerifyModules @("regex","tokenizers","sklearn","scipy") -WheelDir $wheelDir) -and $allOk
    }

    if ($allOk) {
        $allOk = (Invoke-InstallBatch -Name "5g-devtools" -Packages @(
            "pytest","black","ruff"
        ) -VerifyModules @("pytest","black","ruff") -WheelDir $wheelDir) -and $allOk
    }

    if (-not $allOk) {
        Write-Host "  [ERR] 分批安装未完成，请查看失败批次并补齐对应 wheel" -ForegroundColor Red
        exit 1
    }

    Write-Host "  [OK] pip 分批安装与验证完成" -ForegroundColor Green
} else {
    Write-Host "  [ERR] wheel 目录不存在: $wheelDir" -ForegroundColor Red
    exit 1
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
    if (Test-Path "$embSrc\1_Pooling") {
        New-Item -ItemType Directory -Force -Path "$embDst\1_Pooling" | Out-Null
        Copy-Item -Path "$embSrc\1_Pooling\*" -Destination "$embDst\1_Pooling" -Force
    }
    Write-Host "  [OK] 嵌入模型已部署到: $embDst" -ForegroundColor Green
} else {
    Write-Host "  [WARN] 嵌入模型文件缺失，RAG功能将不可用" -ForegroundColor Yellow
}

# -------------------------------------------------------
# 6b. 部署 NLTK 数据
# -------------------------------------------------------
Write-Host ""
Write-Host "[6b] 部署 NLTK 数据..." -ForegroundColor Yellow

$nltkSrc = "$OfflinePkgs\nltk_data"
$nltkDst = "$LocalInstall\nltk_data"
if (Test-Path $nltkSrc) {
    New-Item -ItemType Directory -Force -Path $nltkDst | Out-Null
    Copy-Item -Path "$nltkSrc\*" -Destination $nltkDst -Recurse -Force
    $env:NLTK_DATA = $nltkDst
    [System.Environment]::SetEnvironmentVariable("NLTK_DATA", $nltkDst, "User")
    Write-Host "  [OK] NLTK 数据已部署: $nltkDst" -ForegroundColor Green
} else {
    Write-Host "  [WARN] NLTK 数据目录不存在: $nltkSrc" -ForegroundColor Yellow
}

# -------------------------------------------------------
# 7. 创建本地环境变量文件
# -------------------------------------------------------
Write-Host ""
Write-Host "[7] 创建环境变量文件..." -ForegroundColor Yellow

$envContent = @"
# 本地 LLM 开发环境配置
# 离线工作站专用

PROJECT_ROOT=$LocalInstall
NETWORK_PROJECT=$ProjectRoot

MODEL_DIR=$ModelDir
NANBEIGE_MODEL=$ModelDir\Nanbeige.Nanbeige4.1-3B.Q4_K_M.gguf
QWEN_27B_MODEL=$ModelDir\Qwen3.5-27B-Q4_K_M.gguf
QWEN_35B_MODEL=$ModelDir\Qwen3.5-35B-A3B-IQ4_XS.gguf

LLAMA_SERVER=$LlamaDir\llama-server.exe
EMBEDDING_MODEL=$LocalInstall\embeddings\bge-small-zh-v1.5
NLTK_DATA=$LocalInstall\nltk_data

LITELLM_MASTER_KEY=local-dev-key
LITELLM_CONFIG=$ProjectRoot\configs\litellm-router.yaml

NANBEIGE_PORT=8080
QWEN_27B_PORT=8081
QWEN_35B_PORT=8082
LITELLM_PORT=8000

OPENAI_API_BASE=http://127.0.0.1:8000/v1
OPENAI_API_KEY=local-dev-key
"@

New-Item -ItemType Directory -Force -Path $LocalInstall | Out-Null
$envContent | Out-File "$LocalInstall\.env" -Encoding UTF8
try {
    $envContent | Out-File "$ProjectRoot\.env" -Encoding UTF8 -ErrorAction Stop
    Write-Host "  [OK] .env 已创建（本地 + 网盘）" -ForegroundColor Green
} catch {
    Write-Host "  [OK] .env 已创建（本地: $LocalInstall\.env）" -ForegroundColor Green
    Write-Host "  [WARN] 网盘 .env 写入失败（网盘可能只读），本地版本已可用" -ForegroundColor Yellow
}

# -------------------------------------------------------
# 验证安装
# -------------------------------------------------------
Write-Host ""
Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  安装验证" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""
python --version
Write-Host ""
Write-Host "关键库版本:" -ForegroundColor White
python -c "
pkgs = [('litellm','litellm'),('openai','openai'),('crewai','crewai'),('llama_index','llama_index'),('fastapi','fastapi'),('torch','torch'),('sentence_transformers','sentence_transformers')]
for mod, name in pkgs:
    try:
        import importlib; m = importlib.import_module(mod)
        ver = getattr(m, '__version__', 'ok')
        print(f'  [OK]  {name}: {ver}')
    except:
        print(f'  [ERR] {name}: 未安装')
"
Write-Host ""
Write-Host "依赖一致性检查 (pip check):" -ForegroundColor White
pip check 2>&1 | ForEach-Object { Write-Host "  $_" }
if ($LASTEXITCODE -eq 0) {
    Write-Host "  [OK] 未发现依赖冲突" -ForegroundColor Green
} else {
    Write-Host "  [WARN] 存在依赖元数据冲突（常见于 crewai 与 transformers 生态版本约束不一致）" -ForegroundColor Yellow
    Write-Host "  [WARN] 当前以 import 验证为准：关键库可导入即可继续使用；若需零冲突，建议拆分为双环境。" -ForegroundColor Yellow
}
Write-Host ""
$serverExe = Get-ChildItem -Path $LlamaDir -Recurse -Filter "llama-server.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
if ($serverExe) {
    Write-Host "llama-server: [OK] $($serverExe.FullName)" -ForegroundColor Green
} else {
    Write-Host "llama-server: [ERR] 未找到" -ForegroundColor Red
}
Write-Host ""
Write-Host "============================================" -ForegroundColor Cyan
Write-Host "  步骤 5-7 完成！" -ForegroundColor Green
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "下一步:"
Write-Host "  1. 启动模型:  .\start-services.ps1 -Model nanbeige"
Write-Host "  2. 启动路由:  .\start-services.ps1 -LiteLLM"
Write-Host ""