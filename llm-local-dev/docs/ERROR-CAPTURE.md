# 🔧 离线工作站错误捕获指南

> 解决痛点：离线电脑报错后，需高效地将错误信息带到联网笔记本与 AI Agent 交互

---

## 快速使用

### 一步到位（推荐）

在离线工作站的 **项目目录** 下运行：

```powershell
python scripts\capture-errors.py
```

脚本会自动：
1. 抓取最近的终端报错（最后 200 行）
2. 收集系统环境信息（Python版本、pip包、GPU状态、CUDA版本）
3. 检查关键服务状态（llama-server、LiteLLM）
4. 生成结构化报告文件到 **网盘** `docs/error-reports/`
5. 同时复制到剪贴板

然后在联网笔记本上：
- 打开 `docs/error-reports/` 下最新的报告文件
- 直接粘贴到 AI Agent 对话框

---

## 使用场景

### 场景1：运行脚本报错

```powershell
# 先运行你的命令（会报错）
python agents\crewai\crew_example.py 2>&1 | Tee-Object -FilePath logs\last_run.log

# 然后运行错误捕获
python scripts\capture-errors.py --log logs\last_run.log
```

### 场景2：服务启动失败

```powershell
# 服务启动出错
.\scripts\start-services.ps1 -Model nanbeige 2>&1 | Tee-Object -FilePath logs\last_run.log

# 捕获错误
python scripts\capture-errors.py --log logs\last_run.log --check-services
```

### 场景3：pip 安装报错

```powershell
# 安装过程出错
pip install --no-index --find-links=offline-packages\pip-wheels litellm 2>&1 | Tee-Object -FilePath logs\pip_install.log

# 捕获
python scripts\capture-errors.py --log logs\pip_install.log
```

### 场景4：自动监控（后台运行）

```powershell
# 后台监控模式 — 每60秒检查一次，发现错误自动生成报告
python scripts\capture-errors.py --watch --interval 60
```

---

## 报告格式

生成的报告是 Markdown 格式，结构化便于 AI Agent 解析：

```markdown
# 🚨 错误报告 — 2026-02-27 16:30:00

## 错误信息
<最后 200 行终端输出或日志文件内容>

## 系统环境
- OS: Windows 11 Pro
- Python: 3.11.9
- GPU: NVIDIA RTX A4500 20GB
- CUDA: 12.4
- Driver: 560.94

## 已安装的 pip 包
<pip list 输出>

## 服务状态
<各端口检查结果>

## 文件检查
<关键文件存在性检查>
```

---

## 与 AI Agent 交互的最佳实践

### 粘贴模板

```
我的离线工作站运行出现以下错误，请帮我分析并给出修复方案。

<粘贴 error-reports 下的报告内容>

请注意：
1. 这是离线机器，不能联网安装任何包
2. 如需新的文件，请告诉我需要下载什么到哪个目录
3. 所有修复操作请给出完整的命令
```

### 高效交互技巧

1. **先运行捕获脚本**，而不是手动复制粘贴终端
2. **附带完整报告**，不要只贴错误最后一行
3. **说明你正在做什么操作**时报的错
4. 如果 Agent 给了修复命令，运行后 **再次运行捕获脚本** 确认是否修复
