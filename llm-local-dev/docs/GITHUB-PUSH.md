# GitHub 推送指南

## 背景说明

本项目位于网络共享路径 `\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT`，Git 无法直接在 UNC 网络路径上初始化仓库（无法创建 `.git` 目录）。

**解决方案：** 使用脚本将文件同步到本地临时目录 `C:\temp\CFD_AGENT`，在本地完成 git 操作后推送到 GitHub。

---

## 一键推送命令

在 PowerShell 中运行以下命令：

```powershell
& "Z:\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\scripts\sync-to-github.ps1"
```

或者如果网络驱动器映射不同，用 UNC 路径：

```powershell
& "\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT\llm-local-dev\scripts\sync-to-github.ps1"
```

---

## 脚本说明

脚本 `scripts/sync-to-github.ps1` 会自动完成以下步骤：

1. **同步文件** — 用 `robocopy` 将网络路径的最新文件覆盖到本地 `C:\temp\CFD_AGENT`，排除 `offline-packages` 文件夹
2. **暂存变更** — `git add -A`
3. **提交** — 自动生成带时间戳的 commit message（也可手动指定）
4. **推送** — `git push origin main`

---

## 首次使用（初始化）

如果 `C:\temp\CFD_AGENT` 不存在或 git 仓库丢失，脚本会自动重新初始化。

**前提条件：**
- Git 已安装
- Git 全局配置已设置（脚本会检查并提示）
- GitHub Personal Access Token (PAT) 已通过 Windows 凭据管理器保存

### 配置 PAT 认证

1. 访问 [https://github.com/settings/tokens/new](https://github.com/settings/tokens/new)
2. 填写 Note，勾选 **repo** 权限，点击 Generate token
3. 复制 token（只显示一次）
4. 在 PowerShell 中运行：

```powershell
git credential approve
```

或直接运行一次推送，Windows 凭据管理器弹窗时：
- **用户名**：你的 GitHub 用户名（`fengniudashen`）
- **密码**：填入 PAT（不是 GitHub 登录密码）

凭据会被 Windows 凭据管理器保存，之后无需重复输入。

---

## 手动分步操作

如需手动控制，可按以下步骤操作：

```powershell
# 1. 同步文件到本地
robocopy "\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT" "C:\temp\CFD_AGENT" /E /XD "offline-packages" /NFL /NDL /NJH /NJS

# 2. 进入本地仓库
cd C:\temp\CFD_AGENT

# 3. 查看变更
git status

# 4. 暂存并提交
git add -A
git commit -m "你的提交说明"

# 5. 推送
git push origin main
```

---

## 常见问题

### 推送时要求输入密码
GitHub 已停止支持账户密码，需使用 PAT。密码栏填入 PAT token。

### 推送被拒绝（rejected）
```powershell
git pull origin main --rebase
git push origin main
```

### 本地仓库丢失
删除 `C:\temp\CFD_AGENT` 后重新运行脚本，脚本会自动重新初始化。

### 查看推送历史
```powershell
cd C:\temp\CFD_AGENT
git log --oneline -10
```

---

## 仓库信息

| 项目 | 内容 |
|------|------|
| GitHub 仓库 | https://github.com/fengniudashen/CFD_AGENT |
| 本地缓存路径 | `C:\temp\CFD_AGENT` |
| 网络源路径 | `\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT` |
| 排除目录 | `llm-local-dev/offline-packages/` |
| 推送分支 | `main` |
