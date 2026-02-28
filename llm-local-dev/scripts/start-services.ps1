# ============================================================
# start-services.ps1
# 离线工作站 — 启动 LLM 服务 & LiteLLM 路由
# ============================================================

param(
    [ValidateSet("nanbeige", "qwen27b", "qwen35b", "all")]
    [string]$Model = "",
    
    [switch]$LiteLLM,
    [switch]$StopAll,
    [switch]$Status
)

$ErrorActionPreference = "Continue"

# -------------------------------------------------------
# 路径配置
# -------------------------------------------------------
$NetworkProject = "\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT\llm-local-dev"
$LocalInstall = "D:\llm-local-dev"
$ModelDir = "D:\AI_Models\curently_using_LLM"
$LogDir = "$LocalInstall\logs"
$VenvPython = "$LocalInstall\venv\Scripts\python.exe"

# 查找 llama-server.exe
$LlamaServer = $null
$serverPathFile = "$LocalInstall\llama-cpp\SERVER_PATH.txt"
if (Test-Path $serverPathFile) {
    $LlamaServer = (Get-Content $serverPathFile -First 1).Trim()
}
if (-not $LlamaServer -or -not (Test-Path $LlamaServer -ErrorAction SilentlyContinue)) {
    $found = Get-ChildItem -Path "$LocalInstall\llama-cpp" -Recurse -Filter "llama-server.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { $LlamaServer = $found.FullName }
}

# 确保日志目录存在
New-Item -ItemType Directory -Force -Path $LogDir -ErrorAction SilentlyContinue | Out-Null

# -------------------------------------------------------
# 模型配置映射
# -------------------------------------------------------
$ModelConfigs = @{
    "nanbeige" = @{
        Name = "Nanbeige-3B (快速日常)"
        Model = "$ModelDir\Nanbeige.Nanbeige4.1-3B.Q4_K_M.gguf"
        Port = 8080
        GpuLayers = -1          # 全部加载到GPU
        CtxSize = 262144         # 256k 满上下文
        Threads = 16
        BatchSize = 2048
        UBatchSize = 512
        FlashAttn = $true
        WebUI = $true
        Log = "$LogDir\nanbeige.log"
    }
    "qwen27b" = @{
        Name = "Qwen3.5-27B (代码专用)"
        Model = "$ModelDir\Qwen3.5-27B-Q4_K_M.gguf"
        Port = 8081
        GpuLayers = -1          # 全量GPU（15.2GB，A4500 20GB可容纳）
        CtxSize = 32768          # 32k上下文，KV Cache仅~1.5GB，显存充裕
        Threads = 16
        BatchSize = 1024
        UBatchSize = 256
        FlashAttn = $true
        WebUI = $true
        Log = "$LogDir\qwen27b.log"
    }
    "qwen35b" = @{
        Name = "Qwen3.5-35B (复杂推理)"
        Model = "$ModelDir\Qwen3.5-35B-A3B-IQ4_XS.gguf"
        Port = 8082
        GpuLayers = 30          # 保守值，避免OOM
        CtxSize = 16384
        Threads = 16
        BatchSize = 1024
        UBatchSize = 256
        FlashAttn = $true
        WebUI = $true
        Log = "$LogDir\qwen35b.log"
    }
}

# -------------------------------------------------------
# 函数：启动模型
# -------------------------------------------------------
function Start-LlamaModel {
    param([string]$ModelKey)
    
    $cfg = $ModelConfigs[$ModelKey]
    
    Write-Host "启动模型: $($cfg.Name)" -ForegroundColor Cyan
    Write-Host "  模型文件: $($cfg.Model)"
    Write-Host "  端口: $($cfg.Port)"
    Write-Host "  GPU层: $($cfg.GpuLayers)"
    Write-Host "  上下文: $($cfg.CtxSize)"
    
    # 检查模型文件
    if (-not (Test-Path $cfg.Model)) {
        Write-Host "  [ERR] 模型文件不存在: $($cfg.Model)" -ForegroundColor Red
        return
    }
    
    # 检查端口占用
    $portUsed = Get-NetTCPConnection -LocalPort $cfg.Port -ErrorAction SilentlyContinue
    if ($portUsed) {
        Write-Host "  [WARN]  端口 $($cfg.Port) 已被占用" -ForegroundColor Yellow
        $proc = Get-Process -Id $portUsed.OwningProcess -ErrorAction SilentlyContinue
        Write-Host "  占用进程: $($proc.ProcessName) (PID: $($proc.Id))" -ForegroundColor Yellow
        return
    }
    
    # 检查 llama-server
    if (-not $LlamaServer -or -not (Test-Path $LlamaServer)) {
        Write-Host "  [ERR] llama-server.exe 不存在，请先运行 install-offline.ps1" -ForegroundColor Red
        return
    }
    
    # 构建参数
    $args = @(
        "--model", $cfg.Model,
        "--n-gpu-layers", $cfg.GpuLayers,
        "--ctx-size", $cfg.CtxSize,
        "--threads", $cfg.Threads,
        "--batch-size", $cfg.BatchSize,
        "--ubatch-size", $cfg.UBatchSize,
        "--host", "0.0.0.0",
        "--port", $cfg.Port,
        "--metrics",
        "--cache-type-k", "q4_0",
        "--cache-type-v", "q4_0"
    )
    
    if ($cfg.FlashAttn) { $args += "--flash-attn"; $args += "on" }
    if ($cfg.WebUI) { $args += "--webui" }
    
    # 启动进程
    Write-Host "  启动中..."
    $process = Start-Process -FilePath $LlamaServer -ArgumentList $args `
        -RedirectStandardOutput $cfg.Log `
        -RedirectStandardError "$($cfg.Log).err" `
        -PassThru -WindowStyle Hidden
    
    Write-Host "  PID: $($process.Id)"
    
    # 保存 PID
    $process.Id | Out-File "$LogDir\$ModelKey.pid" -Encoding UTF8
    
    # 等待启动
    Write-Host "  等待服务就绪..."
    $ready = $false
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep -Seconds 2
        try {
            $health = Invoke-RestMethod -Uri "http://127.0.0.1:$($cfg.Port)/health" -TimeoutSec 3
            if ($health.status -eq "ok") {
                $ready = $true
                break
            }
        } catch { }
        Write-Host "  ... ($($i * 2)s)" -NoNewline
    }
    
    Write-Host ""
    if ($ready) {
        Write-Host "  [OK] $($cfg.Name) 启动成功！" -ForegroundColor Green
        Write-Host "  API:  http://127.0.0.1:$($cfg.Port)/v1" -ForegroundColor Green
        if ($cfg.WebUI) {
            Write-Host "  WebUI: http://127.0.0.1:$($cfg.Port)" -ForegroundColor Green
        }
    } else {
        Write-Host "  [WARN]  服务可能仍在加载中，请稍后检查" -ForegroundColor Yellow
        Write-Host "  日志: $($cfg.Log)" -ForegroundColor Yellow
    }
}

# -------------------------------------------------------
# 函数：启动 LiteLLM
# -------------------------------------------------------
function Start-LiteLLMRouter {
    Write-Host "启动 LiteLLM Router..." -ForegroundColor Cyan
    
    if (-not (Test-Path $VenvPython)) {
        Write-Host "  [ERR] Python 虚拟环境不存在: $VenvPython" -ForegroundColor Red
        Write-Host "  请先运行 install-offline.ps1" -ForegroundColor Yellow
        return
    }
    
    $configFile = "$NetworkProject\configs\litellm-router.yaml"
    if (-not (Test-Path $configFile)) {
        Write-Host "  [ERR] LiteLLM 配置不存在: $configFile" -ForegroundColor Red
        return
    }
    
    # 检查端口
    $portUsed = Get-NetTCPConnection -LocalPort 8000 -ErrorAction SilentlyContinue
    if ($portUsed) {
        Write-Host "  [WARN]  端口 8000 已被占用" -ForegroundColor Yellow
        return
    }
    
    $litellmLog = "$LogDir\litellm.log"
    
    # 启动
    $process = Start-Process -FilePath $VenvPython -ArgumentList @(
        "-m", "litellm",
        "--config", $configFile,
        "--port", "8000",
        "--host", "0.0.0.0"
    ) -RedirectStandardOutput $litellmLog `
      -RedirectStandardError "$litellmLog.err" `
      -PassThru -WindowStyle Hidden
    
    Write-Host "  PID: $($process.Id)"
    $process.Id | Out-File "$LogDir\litellm.pid" -Encoding UTF8
    
    # 等待启动
    Write-Host "  等待服务就绪..."
    $ready = $false
    for ($i = 0; $i -lt 30; $i++) {
        Start-Sleep -Seconds 2
        try {
            $resp = Invoke-RestMethod -Uri "http://127.0.0.1:8000/health" -TimeoutSec 3
            $ready = $true
            break
        } catch { }
    }
    
    if ($ready) {
        Write-Host "  [OK] LiteLLM Router 启动成功!" -ForegroundColor Green
        Write-Host "  API:  http://127.0.0.1:8000/v1" -ForegroundColor Green
    } else {
        Write-Host "  [WARN]  LiteLLM 可能仍在启动，请稍后检查" -ForegroundColor Yellow
    }
}

# -------------------------------------------------------
# 函数：查看状态
# -------------------------------------------------------
function Show-Status {
    Write-Host ""
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host "  服务状态" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Cyan
    
    $services = @(
        @{Name="Nanbeige-3B"; Port=8080; Pid="$LogDir\nanbeige.pid"},
        @{Name="Qwen-27B";    Port=8081; Pid="$LogDir\qwen27b.pid"},
        @{Name="Qwen-35B";    Port=8082; Pid="$LogDir\qwen35b.pid"},
        @{Name="LiteLLM";     Port=8000; Pid="$LogDir\litellm.pid"}
    )
    
    foreach ($svc in $services) {
        $status = "⬜ 未启动"
        $detail = ""
        
        try {
            $health = Invoke-RestMethod -Uri "http://127.0.0.1:$($svc.Port)/health" -TimeoutSec 2
            $status = "[OK] 运行中"
            if ($health.status) { $detail = "($($health.status))" }
        } catch {
            if (Test-Path $svc.Pid) {
                $pid = Get-Content $svc.Pid -First 1
                $proc = Get-Process -Id $pid -ErrorAction SilentlyContinue
                if ($proc) {
                    $status = "🔄 启动中"
                    $detail = "(PID: $pid)"
                }
            }
        }
        
        Write-Host "  $($svc.Name.PadRight(15)) :$($svc.Port)  $status $detail"
    }
    Write-Host ""
}

# -------------------------------------------------------
# 函数：停止所有服务
# -------------------------------------------------------
function Stop-AllServices {
    Write-Host "停止所有服务..." -ForegroundColor Yellow
    
    $pidFiles = Get-ChildItem "$LogDir\*.pid" -ErrorAction SilentlyContinue
    foreach ($pf in $pidFiles) {
        $procId = Get-Content $pf -First 1
        $proc = Get-Process -Id $procId -ErrorAction SilentlyContinue
        if ($proc) {
            Write-Host "  停止 $($pf.BaseName) (PID: $procId)..."
            Stop-Process -Id $procId -Force
        }
        Remove-Item $pf -Force
    }
    
    # 额外清理所有残留 llama-server 进程（含未登记 pid 的）
    $remaining = Get-Process -Name "llama-server" -ErrorAction SilentlyContinue
    foreach ($r in $remaining) {
        Write-Host "  清理残留 llama-server (PID: $($r.Id))..."
        Stop-Process -Id $r.Id -Force
    }
    
    Write-Host "  [OK] 全部已停止" -ForegroundColor Green
}

# -------------------------------------------------------
# 主逻辑
# -------------------------------------------------------

if ($Status) {
    Show-Status
    exit 0
}

if ($StopAll) {
    Stop-AllServices
    exit 0
}

if ($Model) {
    if ($Model -eq "all") {
        # 注意：同时启动全部模型会占用大量显存
        Write-Host "[WARN]  同时启动所有模型需要大量显存，建议按需启动" -ForegroundColor Yellow
        Start-LlamaModel "nanbeige"
        Start-LlamaModel "qwen27b"
    } else {
        Start-LlamaModel $Model
    }
}

if ($LiteLLM) {
    Start-LiteLLMRouter
}

if (-not $Model -and -not $LiteLLM) {
    Write-Host "用法:" -ForegroundColor Cyan
    Write-Host "  .\start-services.ps1 -Model nanbeige         # 启动 Nanbeige-3B"
    Write-Host "  .\start-services.ps1 -Model qwen27b          # 启动 Qwen-27B"
    Write-Host "  .\start-services.ps1 -Model qwen35b          # 启动 Qwen-35B"
    Write-Host "  .\start-services.ps1 -Model nanbeige -LiteLLM  # 启动模型 + 路由"
    Write-Host "  .\start-services.ps1 -Status                 # 查看状态"
    Write-Host "  .\start-services.ps1 -StopAll                # 停止所有服务"
    Write-Host ""
    Write-Host "常用组合:" -ForegroundColor Cyan
    Write-Host "  # 日常使用（快速响应）"
    Write-Host "  .\start-services.ps1 -Model nanbeige -LiteLLM"
    Write-Host ""
    Write-Host "  # 代码开发（高质量）"
    Write-Host "  .\start-services.ps1 -Model qwen27b -LiteLLM"
    Write-Host ""
    Show-Status
}
