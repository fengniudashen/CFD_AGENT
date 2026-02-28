# ============================================================
# 离线工作站 — 快速开始指南
# ============================================================
#
# 前提：已在联网笔记本上运行过下载脚本，网盘 offline-packages 目录有文件
#
# 步骤 1：安装环境（首次运行）
#   powershell -ExecutionPolicy Bypass -File "\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\scripts\install-offline.ps1"
#
# 步骤 2：启动模型 + 路由
#   cd D:\llm-local-dev
#   .\venv\Scripts\Activate.ps1
#   powershell -ExecutionPolicy Bypass -File "\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\scripts\start-services.ps1" -Model nanbeige -LiteLLM
#
# 步骤 3：测试
#   python "\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\examples\python-client.py"
#
# 步骤 4：停止
#   powershell -ExecutionPolicy Bypass -File "\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\scripts\start-services.ps1" -StopAll
# ============================================================

Write-Host @"

========================================
    离线工作站快速开始
========================================

请选择操作:
  1. 首次安装（安装Python/依赖/llama.cpp）
  2. 启动 Nanbeige-3B + LiteLLM（日常使用）
  3. 启动 Qwen-27B + LiteLLM（代码开发）
  4. 启动 Qwen-35B + LiteLLM（复杂推理）
  5. 查看服务状态
  6. 停止所有服务
  7. 运行测试
  0. 退出

"@

$ScriptsDir = "\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\scripts"

$choice = Read-Host "输入选项 (0-7)"

switch ($choice) {
    "1" {
        Write-Host "开始安装..." -ForegroundColor Yellow
        & powershell -ExecutionPolicy Bypass -File "$ScriptsDir\install-offline.ps1"
    }
    "2" {
        Write-Host "启动 Nanbeige-3B + LiteLLM..." -ForegroundColor Cyan
        & powershell -ExecutionPolicy Bypass -File "$ScriptsDir\start-services.ps1" -Model nanbeige -LiteLLM
    }
    "3" {
        Write-Host "启动 Qwen-27B + LiteLLM..." -ForegroundColor Cyan
        & powershell -ExecutionPolicy Bypass -File "$ScriptsDir\start-services.ps1" -Model qwen27b -LiteLLM
    }
    "4" {
        Write-Host "启动 Qwen-35B + LiteLLM..." -ForegroundColor Cyan
        & powershell -ExecutionPolicy Bypass -File "$ScriptsDir\start-services.ps1" -Model qwen35b -LiteLLM
    }
    "5" {
        & powershell -ExecutionPolicy Bypass -File "$ScriptsDir\start-services.ps1" -Status
    }
    "6" {
        & powershell -ExecutionPolicy Bypass -File "$ScriptsDir\start-services.ps1" -StopAll
    }
    "7" {
        Write-Host "运行 API 测试..." -ForegroundColor Yellow
        $venv = "D:\llm-local-dev\venv\Scripts\python.exe"
        if (Test-Path $venv) {
            & $venv "\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\examples\python-client.py"
        } else {
            Write-Host "请先运行安装（选项1）" -ForegroundColor Red
        }
    }
    "0" { exit 0 }
    default { Write-Host "无效选项" -ForegroundColor Red }
}
