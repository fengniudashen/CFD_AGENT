#!/usr/bin/env python3
"""
capture-errors.py — 离线工作站错误捕获与报告生成工具

功能：
  1. 抓取终端/日志文件中的错误信息
  2. 收集系统环境信息（Python、GPU、CUDA、pip包）
  3. 检查关键服务状态
  4. 生成结构化 Markdown 报告
  5. 保存到网盘 docs/error-reports/ 并复制到剪贴板

使用方式：
  python capture-errors.py                          # 基本模式
  python capture-errors.py --log logs/last_run.log  # 指定日志文件
  python capture-errors.py --check-services         # 包含服务检查
  python capture-errors.py --watch --interval 60    # 后台监控模式
"""

import argparse
import datetime
import json
import os
import platform
import re
import shutil
import socket
import subprocess
import sys
import time
from pathlib import Path

# ============================================================
# 配置
# ============================================================

# 自动检测项目根目录
SCRIPT_DIR = Path(__file__).resolve().parent
PROJECT_ROOT = SCRIPT_DIR.parent
NETWORK_DRIVE = Path(r"\\10.192.38.156\ufx\AutoTools\From_Qimin\AI_AGENT\llm-local-dev")

# 报告输出目录（优先网盘，回退本地）
if NETWORK_DRIVE.exists():
    REPORT_DIR = NETWORK_DRIVE / "docs" / "error-reports"
else:
    REPORT_DIR = PROJECT_ROOT / "docs" / "error-reports"

REPORT_DIR.mkdir(parents=True, exist_ok=True)

# 关键服务端口定义
SERVICES = {
    "llama-server (Nanbeige-3B)": 8080,
    "llama-server (Qwen-27B)": 8081,
    "llama-server (Qwen-35B)": 8082,
    "LiteLLM Router": 8000,
    "Web UI": 8888,
}

# 关键文件检查列表
CRITICAL_FILES = [
    ("llama-server.exe", r"D:\llm-local-dev\llama-cpp\llama-server.exe"),
    ("嵌入模型", r"D:\llm-local-dev\embeddings\bge-small-zh-v1.5\model.safetensors"),
    ("Nanbeige 模型", r"D:\AI_Models\curently_using_LLM\Nanbeige.Nanbeige4.1-3B.Q4_K_M.gguf"),
    ("Qwen-27B 模型", r"D:\AI_Models\curently_using_LLM\Qwen3.5-27B-Q4_K_M.gguf"),
    ("Qwen-35B 模型", r"D:\AI_Models\curently_using_LLM\Qwen3.5-35B-A3B-IQ4_XS.gguf"),
    (".env 文件", r"D:\llm-local-dev\.env"),
    ("LiteLLM 配置", str(NETWORK_DRIVE / "configs" / "litellm-router.yaml")),
]


# ============================================================
# 信息收集函数
# ============================================================

def run_cmd(cmd: str, timeout: int = 30) -> str:
    """运行命令并返回输出，超时或出错返回错误信息"""
    try:
        result = subprocess.run(
            cmd, shell=True, capture_output=True, text=True,
            timeout=timeout, encoding="utf-8", errors="replace"
        )
        output = result.stdout.strip()
        if result.stderr.strip():
            output += "\n" + result.stderr.strip()
        return output or "(无输出)"
    except subprocess.TimeoutExpired:
        return "(命令超时)"
    except Exception as e:
        return f"(执行失败: {e})"


def get_system_info() -> dict:
    """收集系统环境信息"""
    info = {
        "os": f"{platform.system()} {platform.release()} {platform.version()}",
        "machine": platform.machine(),
        "hostname": socket.gethostname(),
        "python_version": sys.version,
        "python_executable": sys.executable,
        "cwd": os.getcwd(),
    }

    # conda 环境信息
    conda_prefix = os.environ.get("CONDA_PREFIX", "")
    conda_env = os.environ.get("CONDA_DEFAULT_ENV", "")
    if conda_prefix:
        info["conda_env"] = conda_env
        info["conda_prefix"] = conda_prefix
    
    # 虚拟环境信息
    venv = os.environ.get("VIRTUAL_ENV", "")
    if venv:
        info["virtual_env"] = venv

    return info


def get_gpu_info() -> str:
    """获取 GPU 信息"""
    return run_cmd(
        'nvidia-smi --query-gpu=name,driver_version,memory.total,memory.used,'
        'memory.free,temperature.gpu,utilization.gpu '
        '--format=csv,noheader,nounits'
    )


def get_cuda_info() -> str:
    """获取 CUDA 版本信息"""
    # 尝试 nvcc
    nvcc = run_cmd("nvcc --version")
    # 尝试 PyTorch CUDA
    torch_cuda = run_cmd(
        'python -c "import torch; '
        "print(f'PyTorch CUDA: {torch.version.cuda}'); "
        "print(f'cuDNN: {torch.backends.cudnn.version() if torch.backends.cudnn.is_available() else \"N/A\"}'); "
        "print(f'GPU available: {torch.cuda.is_available()}'); "
        "print(f'GPU count: {torch.cuda.device_count()}'); "
        '[print(f"  [{i}] {torch.cuda.get_device_name(i)}") for i in range(torch.cuda.device_count())]'
        '"'
    )
    return f"--- nvcc ---\n{nvcc}\n\n--- PyTorch CUDA ---\n{torch_cuda}"


def get_pip_list() -> str:
    """获取已安装的 pip 包列表"""
    return run_cmd("pip list --format=columns")


def get_conda_list() -> str:
    """获取 conda 包列表"""
    if os.environ.get("CONDA_PREFIX"):
        return run_cmd("conda list")
    return "(未在 conda 环境中)"


def check_port(port: int) -> bool:
    """检查端口是否在监听"""
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
            s.settimeout(2)
            result = s.connect_ex(("127.0.0.1", port))
            return result == 0
    except Exception:
        return False


def check_services() -> list:
    """检查所有关键服务状态"""
    results = []
    for name, port in SERVICES.items():
        alive = check_port(port)
        status = "✅ 运行中" if alive else "❌ 未启动"
        results.append(f"| {name} | {port} | {status} |")
    return results


def check_critical_files() -> list:
    """检查关键文件是否存在"""
    results = []
    for label, path in CRITICAL_FILES:
        exists = os.path.exists(path)
        if exists:
            try:
                size = os.path.getsize(path)
                if size > 1024 * 1024 * 1024:
                    size_str = f"{size / (1024**3):.2f} GB"
                elif size > 1024 * 1024:
                    size_str = f"{size / (1024**2):.1f} MB"
                else:
                    size_str = f"{size / 1024:.0f} KB"
                results.append(f"| {label} | ✅ 存在 | {size_str} | `{path}` |")
            except Exception:
                results.append(f"| {label} | ✅ 存在 | — | `{path}` |")
        else:
            results.append(f"| {label} | ❌ 缺失 | — | `{path}` |")
    return results


def get_log_content(log_path: str = None, tail_lines: int = 200) -> str:
    """获取日志/终端内容"""
    if log_path and os.path.exists(log_path):
        try:
            with open(log_path, "r", encoding="utf-8", errors="replace") as f:
                lines = f.readlines()
            if len(lines) > tail_lines:
                content = f"(显示最后 {tail_lines} 行，共 {len(lines)} 行)\n\n"
                content += "".join(lines[-tail_lines:])
            else:
                content = "".join(lines)
            return content
        except Exception as e:
            return f"(读取日志失败: {e})"
    
    # 如果没有指定日志文件，尝试找最近的日志
    log_dirs = [
        Path(r"D:\llm-local-dev\logs"),
        PROJECT_ROOT / "logs",
    ]
    
    latest_log = None
    latest_time = 0
    for log_dir in log_dirs:
        if log_dir.exists():
            for f in log_dir.glob("*.log"):
                mtime = f.stat().st_mtime
                if mtime > latest_time:
                    latest_time = mtime
                    latest_log = f
    
    if latest_log:
        return get_log_content(str(latest_log), tail_lines)
    
    return "(未找到日志文件，请使用 --log 参数指定日志路径)"


def get_recent_terminal_errors() -> str:
    """尝试获取最近的 PowerShell 错误"""
    # 从 PowerShell $Error 变量获取最近错误
    ps_errors = run_cmd(
        'powershell -NoProfile -Command "'
        '$Error | Select-Object -First 10 | ForEach-Object { '
        '$_.ToString(); "---" '
        '}"'
    )
    return ps_errors if ps_errors != "(无输出)" else "(无 PowerShell 错误记录)"


def get_env_vars() -> str:
    """获取相关环境变量"""
    relevant = [
        "CONDA_PREFIX", "CONDA_DEFAULT_ENV", "VIRTUAL_ENV",
        "CUDA_PATH", "CUDA_HOME", "CUDA_VISIBLE_DEVICES",
        "PATH", "PYTHONPATH",
        "OPENAI_API_BASE", "OPENAI_API_KEY",
        "LITELLM_MASTER_KEY", "LITELLM_CONFIG",
        "MODEL_DIR", "LLAMA_SERVER",
    ]
    lines = []
    for key in relevant:
        val = os.environ.get(key, "(未设置)")
        if key == "PATH":
            # PATH 太长，只显示关键部分
            paths = val.split(os.pathsep)
            relevant_paths = [p for p in paths if any(
                k in p.lower() for k in ["python", "conda", "cuda", "nvidia", "llm", "llama"]
            )]
            val = os.pathsep.join(relevant_paths) if relevant_paths else "(无相关PATH条目)"
        if key in ("OPENAI_API_KEY", "LITELLM_MASTER_KEY") and val != "(未设置)":
            val = val[:4] + "****"  # 隐藏敏感信息
        lines.append(f"  {key}={val}")
    return "\n".join(lines)


# ============================================================
# 报告生成
# ============================================================

def generate_report(
    log_path: str = None,
    check_svcs: bool = False,
    custom_message: str = None,
) -> str:
    """生成完整的错误报告"""
    
    now = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    timestamp_file = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
    
    sections = []
    
    # 标题
    sections.append(f"# 🚨 错误报告 — {now}\n")
    
    # 自定义消息
    if custom_message:
        sections.append(f"## 问题描述\n\n{custom_message}\n")
    
    # 错误信息
    sections.append("## 错误信息\n")
    log_content = get_log_content(log_path)
    sections.append(f"```\n{log_content}\n```\n")
    
    # 最近的 PowerShell 错误
    terminal_errors = get_recent_terminal_errors()
    if terminal_errors and terminal_errors != "(无 PowerShell 错误记录)":
        sections.append("## PowerShell 最近错误\n")
        sections.append(f"```\n{terminal_errors}\n```\n")
    
    # 系统环境
    sections.append("## 系统环境\n")
    sys_info = get_system_info()
    for k, v in sys_info.items():
        sections.append(f"- **{k}**: `{v}`")
    sections.append("")
    
    # GPU 信息
    sections.append("## GPU 信息\n")
    gpu_info = get_gpu_info()
    sections.append(f"```\n{gpu_info}\n```\n")
    
    # CUDA 信息
    sections.append("## CUDA 信息\n")
    cuda_info = get_cuda_info()
    sections.append(f"```\n{cuda_info}\n```\n")
    
    # 环境变量
    sections.append("## 相关环境变量\n")
    env_vars = get_env_vars()
    sections.append(f"```\n{env_vars}\n```\n")
    
    # 已安装的包
    sections.append("## 已安装的 pip 包\n")
    pip_list = get_pip_list()
    sections.append(f"```\n{pip_list}\n```\n")
    
    # conda 包（如果在 conda 环境中）
    if os.environ.get("CONDA_PREFIX"):
        sections.append("## Conda 包列表\n")
        conda_list = get_conda_list()
        sections.append(f"```\n{conda_list}\n```\n")
    
    # 服务状态
    if check_svcs:
        sections.append("## 服务状态\n")
        sections.append("| 服务 | 端口 | 状态 |")
        sections.append("|------|------|------|")
        for line in check_services():
            sections.append(line)
        sections.append("")
    
    # 关键文件检查
    sections.append("## 关键文件检查\n")
    sections.append("| 文件 | 状态 | 大小 | 路径 |")
    sections.append("|------|------|------|------|")
    for line in check_critical_files():
        sections.append(line)
    sections.append("")
    
    report = "\n".join(sections)
    
    # 保存报告
    report_file = REPORT_DIR / f"error_{timestamp_file}.md"
    report_file.write_text(report, encoding="utf-8")
    
    return str(report_file), report


def copy_to_clipboard(text: str):
    """复制文本到剪贴板（Windows）"""
    try:
        process = subprocess.Popen(
            ["clip.exe"], stdin=subprocess.PIPE, shell=False
        )
        process.communicate(text.encode("utf-16-le"))
        return True
    except Exception:
        return False


# ============================================================
# 监控模式
# ============================================================

def watch_mode(interval: int = 60, log_dir: str = None):
    """后台监控模式 — 定期检查日志文件变化和服务状态"""
    
    watch_dirs = [
        Path(r"D:\llm-local-dev\logs"),
        PROJECT_ROOT / "logs",
    ]
    if log_dir:
        watch_dirs.insert(0, Path(log_dir))
    
    print(f"[监控模式] 每 {interval} 秒检查一次... (Ctrl+C 退出)")
    
    known_files = {}
    error_pattern = re.compile(
        r"(error|exception|traceback|failed|critical|fatal)",
        re.IGNORECASE
    )
    
    while True:
        try:
            for d in watch_dirs:
                if not d.exists():
                    continue
                for f in d.glob("*.log"):
                    mtime = f.stat().st_mtime
                    if f.name in known_files and known_files[f.name] == mtime:
                        continue
                    
                    # 文件有更新
                    known_files[f.name] = mtime
                    content = f.read_text(encoding="utf-8", errors="replace")
                    
                    # 检查是否包含错误
                    if error_pattern.search(content):
                        now = datetime.datetime.now().strftime("%H:%M:%S")
                        print(f"\n[{now}] ⚠️ 发现错误: {f.name}")
                        report_path, _ = generate_report(
                            log_path=str(f), check_svcs=True
                        )
                        print(f"  报告已生成: {report_path}")
            
            # 检查服务
            for name, port in SERVICES.items():
                if not check_port(port):
                    pass  # 服务未运行是正常的，只在报告中关注
            
            time.sleep(interval)
        except KeyboardInterrupt:
            print("\n[监控模式] 已停止")
            break


# ============================================================
# 快速诊断模式
# ============================================================

def quick_diagnose():
    """快速诊断 — 不需要日志文件，直接检查系统状态"""
    
    print("🔍 快速诊断中...\n")
    
    issues = []
    
    # 1. Python 环境
    print(f"  Python: {sys.version.split()[0]}", end="")
    if sys.version_info < (3, 10):
        print(" ⚠️ 版本过低，建议 3.11+")
        issues.append("Python 版本低于 3.10")
    else:
        print(" ✅")
    
    # 2. CUDA/GPU
    gpu_info = run_cmd(
        'nvidia-smi --query-gpu=name,driver_version --format=csv,noheader',
        timeout=10
    )
    if "NVIDIA" in gpu_info:
        print(f"  GPU: {gpu_info.strip()} ✅")
    else:
        print(f"  GPU: ❌ nvidia-smi 不可用")
        issues.append("NVIDIA 驱动未安装或 nvidia-smi 不可用")
    
    # 3. PyTorch GPU
    torch_check = run_cmd(
        'python -c "import torch; '
        'print(f\'CUDA available: {torch.cuda.is_available()}\'); '
        'print(f\'Version: {torch.__version__}\')"'
    )
    if "CUDA available: True" in torch_check:
        print(f"  PyTorch CUDA: ✅")
    elif "CUDA available: False" in torch_check:
        print(f"  PyTorch CUDA: ❌ GPU 不可用 (可能安装了 CPU 版本)")
        issues.append("PyTorch 无法使用 GPU (可能安装了 CPU 版本)")
    else:
        print(f"  PyTorch: ❌ 未安装")
        issues.append("PyTorch 未安装")
    
    # 4. 关键库
    for lib_name in ["litellm", "crewai", "llama_index", "sentence_transformers"]:
        result = run_cmd(f'python -c "import {lib_name}; print({lib_name}.__version__)"')
        if "Error" in result or "失败" in result:
            print(f"  {lib_name}: ❌ 未安装")
            issues.append(f"{lib_name} 未安装")
        else:
            print(f"  {lib_name}: {result.strip()} ✅")
    
    # 5. 服务状态
    print("\n  服务状态:")
    for name, port in SERVICES.items():
        alive = check_port(port)
        status = "✅ 运行中" if alive else "⚪ 未启动"
        print(f"    {name} (:{port}): {status}")
    
    # 6. 关键文件
    print("\n  关键文件:")
    for label, path in CRITICAL_FILES[:3]:  # 只检查前3个最重要的
        exists = os.path.exists(path)
        print(f"    {label}: {'✅' if exists else '❌ 缺失'}")
        if not exists:
            issues.append(f"缺失: {label} ({path})")
    
    # 总结
    print()
    if issues:
        print(f"⚠️ 发现 {len(issues)} 个问题:")
        for i, issue in enumerate(issues, 1):
            print(f"  {i}. {issue}")
        print("\n建议运行完整错误捕获: python scripts/capture-errors.py --check-services")
    else:
        print("✅ 所有检查通过！")
    
    return issues


# ============================================================
# 主程序
# ============================================================

def main():
    parser = argparse.ArgumentParser(
        description="离线工作站错误捕获与诊断工具",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
示例:
  python capture-errors.py                           # 生成基本报告
  python capture-errors.py --log logs/last_run.log   # 指定日志文件
  python capture-errors.py --check-services          # 包含服务状态检查
  python capture-errors.py --diagnose                # 快速诊断模式
  python capture-errors.py --watch                   # 后台监控模式
  python capture-errors.py --message "pip install 报错"  # 附带问题描述
        """
    )
    
    parser.add_argument(
        "--log", "-l", type=str, default=None,
        help="指定日志文件路径"
    )
    parser.add_argument(
        "--check-services", "-s", action="store_true",
        help="检查服务端口状态"
    )
    parser.add_argument(
        "--diagnose", "-d", action="store_true",
        help="快速诊断模式（不生成完整报告）"
    )
    parser.add_argument(
        "--watch", "-w", action="store_true",
        help="后台监控模式"
    )
    parser.add_argument(
        "--interval", "-i", type=int, default=60,
        help="监控间隔秒数（默认60秒）"
    )
    parser.add_argument(
        "--message", "-m", type=str, default=None,
        help="附带的问题描述"
    )
    parser.add_argument(
        "--no-clipboard", action="store_true",
        help="不复制到剪贴板"
    )
    
    args = parser.parse_args()
    
    if args.diagnose:
        quick_diagnose()
        return
    
    if args.watch:
        watch_mode(args.interval)
        return
    
    # 生成报告
    print("📋 收集系统信息...")
    report_path, report_content = generate_report(
        log_path=args.log,
        check_svcs=args.check_services,
        custom_message=args.message,
    )
    
    print(f"\n✅ 报告已保存: {report_path}")
    
    # 复制到剪贴板
    if not args.no_clipboard:
        if copy_to_clipboard(report_content):
            print("📋 已复制到剪贴板 — 可直接粘贴到 AI Agent 对话框")
        else:
            print("⚠️ 剪贴板复制失败，请手动打开报告文件")
    
    print(f"\n报告文件大小: {len(report_content):,} 字符")
    print("下一步: 将报告内容粘贴到联网笔记本的 AI Agent 对话框中")


if __name__ == "__main__":
    main()
