# sync-to-github.ps1
# 将项目从网络路径同步到本地并推送到 GitHub
# 用法: & "Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\scripts\sync-to-github.ps1"
# 用法（带自定义提交说明）: & "...\sync-to-github.ps1" -Message "你的提交说明"

param(
    [string]$Message = ""
)

$ErrorActionPreference = "Stop"

# ── 配置 ──────────────────────────────────────────────────────────────
$SOURCE     = "\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT"
$LOCAL_REPO = "C:\temp\CFD_AGENT"
$REMOTE_URL = "https://github.com/fengniudashen/CFD_AGENT.git"
$BRANCH     = "main"
$EXCLUDE_DIRS = @("offline-packages")
# ──────────────────────────────────────────────────────────────────────

function Write-Step {
    param([string]$Text)
    Write-Host "`n==> $Text" -ForegroundColor Cyan
}

function Write-Success {
    param([string]$Text)
    Write-Host "[OK] $Text" -ForegroundColor Green
}

function Write-Fail {
    param([string]$Text)
    Write-Host "[ERROR] $Text" -ForegroundColor Red
    exit 1
}

# ── 检查 git 是否安装 ─────────────────────────────────────────────────
Write-Step "检查 Git 安装..."
try {
    $gitVersion = git --version 2>&1
    Write-Success $gitVersion
} catch {
    Write-Fail "未找到 git，请先安装 Git for Windows: https://git-scm.com/"
}

# ── 检查 git 全局配置 ─────────────────────────────────────────────────
Write-Step "检查 Git 用户配置..."
$gitName  = git config --global user.name 2>&1
$gitEmail = git config --global user.email 2>&1
if (-not $gitName -or -not $gitEmail) {
    Write-Host "未配置 git 用户信息，正在设置..." -ForegroundColor Yellow
    $inputName  = Read-Host "  请输入 git 用户名"
    $inputEmail = Read-Host "  请输入 git 邮箱"
    git config --global user.name  $inputName
    git config --global user.email $inputEmail
    git config --global credential.helper manager
    Write-Success "Git 用户配置完成"
} else {
    Write-Success "用户: $gitName <$gitEmail>"
}

# ── 检查网络路径可达 ──────────────────────────────────────────────────
Write-Step "检查网络路径..."
if (-not (Test-Path $SOURCE)) {
    Write-Fail "无法访问网络路径: $SOURCE`n请确认网络连接或驱动器映射"
}
Write-Success "网络路径可达"

# ── 同步文件到本地 ────────────────────────────────────────────────────
Write-Step "同步文件到本地 ($LOCAL_REPO)..."
New-Item -ItemType Directory -Path $LOCAL_REPO -Force | Out-Null

$robocopyArgs = @($SOURCE, $LOCAL_REPO, "/E", "/NFL", "/NDL", "/NJH", "/NJS")
foreach ($dir in $EXCLUDE_DIRS) {
    $robocopyArgs += "/XD"
    $robocopyArgs += $dir
}

$result = robocopy @robocopyArgs
# robocopy 退出码 0-7 均为成功（0=无变化，1=有复制）
if ($LASTEXITCODE -ge 8) {
    Write-Fail "robocopy 失败，退出码: $LASTEXITCODE"
}
Write-Success "文件同步完成"

# ── 初始化或验证本地 git 仓库 ─────────────────────────────────────────
Write-Step "检查本地 Git 仓库..."
Push-Location $LOCAL_REPO

$isGitRepo = Test-Path (Join-Path $LOCAL_REPO ".git")
if (-not $isGitRepo) {
    Write-Host "  本地仓库不存在，正在初始化..." -ForegroundColor Yellow
    git init -b $BRANCH | Out-Null
    git remote add origin $REMOTE_URL
    Write-Success "仓库初始化完成"
} else {
    # 确保远程地址正确
    $currentRemote = git remote get-url origin 2>&1
    if ($currentRemote -ne $REMOTE_URL) {
        git remote set-url origin $REMOTE_URL
        Write-Host "  远程地址已更新" -ForegroundColor Yellow
    }
    Write-Success "本地仓库已就绪"
}

# ── 检查是否有变更 ────────────────────────────────────────────────────
Write-Step "检查文件变更..."
git add -A
$statusOutput = git status --short 2>&1
$changedCount = ($statusOutput | Where-Object { $_ -ne "" }).Count

if ($changedCount -eq 0) {
    Write-Host "`n[INFO] 没有新的变更，无需推送。" -ForegroundColor Yellow
    Pop-Location
    exit 0
}

Write-Host "  发现 $changedCount 处变更：" -ForegroundColor Yellow
$statusOutput | Select-Object -First 10 | ForEach-Object { Write-Host "    $_" }
if ($changedCount -gt 10) {
    Write-Host "    ...（共 $changedCount 处）"
}

# ── 生成提交说明 ──────────────────────────────────────────────────────
Write-Step "提交变更..."
if (-not $Message) {
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm"
    $Message = "Update: $timestamp ($changedCount files changed)"
}
Write-Host "  提交说明: $Message"

git commit -m $Message
if ($LASTEXITCODE -ne 0) {
    Write-Fail "git commit 失败"
}
Write-Success "提交完成"

# ── 推送到 GitHub ─────────────────────────────────────────────────────
Write-Step "推送到 GitHub ($REMOTE_URL)..."
Write-Host "  如弹出认证窗口，请输入:" -ForegroundColor Yellow
Write-Host "    用户名: fengniudashen" -ForegroundColor Yellow
Write-Host "    密  码: 你的 GitHub Personal Access Token (PAT)" -ForegroundColor Yellow

git push -u origin $BRANCH 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "`n[WARN] 推送失败，尝试先拉取再推送..." -ForegroundColor Yellow
    git pull origin $BRANCH --rebase 2>&1
    git push -u origin $BRANCH 2>&1
    if ($LASTEXITCODE -ne 0) {
        Pop-Location
        Write-Fail "推送失败！请检查网络或 PAT 认证`n参考文档: llm-local-dev/docs/GITHUB-PUSH.md"
    }
}

Pop-Location

Write-Host ""
Write-Success "推送完成！"
Write-Host "  仓库地址: https://github.com/fengniudashen/CFD_AGENT" -ForegroundColor Cyan
Write-Host "  本地路径: $LOCAL_REPO" -ForegroundColor Cyan
