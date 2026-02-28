#!/usr/bin/env python3
"""
自定义Web监控面板
提供实时GPU/模型/系统状态可视化
"""

import os
import json
import time
import subprocess
from pathlib import Path
from typing import Optional

import psutil
import httpx
from fastapi import FastAPI, Request
from fastapi.responses import HTMLResponse
from fastapi.staticfiles import StaticFiles
from fastapi.templating import Jinja2Templates
from dotenv import load_dotenv

load_dotenv()

app = FastAPI(title="LLM Local Dev Monitor", version="2.0.0")

# 静态文件和模板
BASE_DIR = Path(__file__).parent
app.mount("/static", StaticFiles(directory=str(BASE_DIR / "static")), name="static")
templates = Jinja2Templates(directory=str(BASE_DIR / "templates"))

# 配置
LITELLM_URL = os.getenv("LITELLM_BASE_URL", "http://127.0.0.1:8000")
MODEL_PORTS = {
    "nanbeige-3b-fast": 8080,
    "qwen-27b-code": 8081,
    "qwen-35b-fallback": 8082,
    "nanbeige-3b-deep": 8090,
}


def get_gpu_info() -> Optional[dict]:
    """获取GPU状态"""
    try:
        result = subprocess.run(
            [
                "nvidia-smi",
                "--query-gpu=name,temperature.gpu,utilization.gpu,memory.used,memory.total,power.draw",
                "--format=csv,noheader,nounits",
            ],
            capture_output=True,
            text=True,
            timeout=5,
        )
        if result.returncode == 0:
            parts = [p.strip() for p in result.stdout.strip().split(",")]
            return {
                "name": parts[0],
                "temperature": int(parts[1]),
                "utilization": int(parts[2]),
                "memory_used": int(parts[3]),
                "memory_total": int(parts[4]),
                "memory_pct": round(int(parts[3]) / int(parts[4]) * 100, 1),
                "power": float(parts[5]) if len(parts) > 5 else 0,
            }
    except Exception:
        pass
    return None


def get_system_info() -> dict:
    """获取系统状态"""
    memory = psutil.virtual_memory()
    cpu_freq = psutil.cpu_freq()

    return {
        "cpu_percent": psutil.cpu_percent(interval=0.5),
        "cpu_count": psutil.cpu_count(),
        "cpu_freq": round(cpu_freq.current, 0) if cpu_freq else 0,
        "memory_used_gb": round(memory.used / 1024**3, 1),
        "memory_total_gb": round(memory.total / 1024**3, 1),
        "memory_pct": memory.percent,
        "disk_usage_pct": psutil.disk_usage("/").percent if os.name != "nt" else psutil.disk_usage("C:\\").percent,
    }


async def get_model_status(name: str, port: int) -> dict:
    """检查模型服务状态"""
    status = {
        "name": name,
        "port": port,
        "running": False,
        "health": "unknown",
    }

    try:
        async with httpx.AsyncClient(timeout=3.0) as client:
            resp = await client.get(f"http://localhost:{port}/health")
            if resp.status_code == 200:
                status["running"] = True
                status["health"] = "healthy"
                data = resp.json()
                status["slots_idle"] = data.get("slots_idle", "N/A")
                status["slots_processing"] = data.get("slots_processing", "N/A")
    except Exception:
        status["health"] = "offline"

    return status


@app.get("/", response_class=HTMLResponse)
async def dashboard(request: Request):
    """主面板页面"""
    return templates.TemplateResponse("dashboard.html", {"request": request})


@app.get("/api/status")
async def api_status():
    """API: 获取完整系统状态"""
    gpu = get_gpu_info()
    system = get_system_info()

    models = []
    for name, port in MODEL_PORTS.items():
        status = await get_model_status(name, port)
        models.append(status)

    # LiteLLM状态
    litellm_status = "offline"
    try:
        async with httpx.AsyncClient(timeout=3.0) as client:
            resp = await client.get(f"{LITELLM_URL}/health")
            if resp.status_code == 200:
                litellm_status = "healthy"
    except Exception:
        pass

    return {
        "timestamp": time.strftime("%Y-%m-%d %H:%M:%S"),
        "gpu": gpu,
        "system": system,
        "models": models,
        "litellm": {
            "url": LITELLM_URL,
            "status": litellm_status,
        },
    }


@app.get("/api/gpu/history")
async def gpu_history():
    """API: GPU使用历史（TODO: 实现持久化）"""
    return {"message": "GPU history endpoint - implement with time series DB"}


if __name__ == "__main__":
    import uvicorn

    print("🖥️  启动监控面板: http://localhost:9090")
    uvicorn.run(app, host="0.0.0.0", port=9090, log_level="info")
