#!/usr/bin/env python3
"""
显存占用测试
监控不同模型配置下的GPU显存使用情况
"""

import time
import json
import subprocess
import argparse
from pathlib import Path
from typing import Optional
from dataclasses import dataclass, asdict


@dataclass
class MemorySnapshot:
    timestamp: str
    gpu_memory_used_mb: int
    gpu_memory_total_mb: int
    gpu_memory_pct: float
    gpu_utilization_pct: int
    gpu_temperature: int


@dataclass
class MemoryTestResult:
    model: str
    port: int
    baseline_mb: int
    loaded_mb: int
    inference_peak_mb: int
    model_size_mb: int
    snapshots: list


def get_gpu_info() -> Optional[MemorySnapshot]:
    """获取GPU当前状态"""
    try:
        result = subprocess.run(
            [
                "nvidia-smi",
                "--query-gpu=memory.used,memory.total,utilization.gpu,temperature.gpu",
                "--format=csv,noheader,nounits",
            ],
            capture_output=True,
            text=True,
            timeout=10,
        )

        if result.returncode == 0:
            parts = result.stdout.strip().split(",")
            used = int(parts[0].strip())
            total = int(parts[1].strip())
            util = int(parts[2].strip())
            temp = int(parts[3].strip())

            return MemorySnapshot(
                timestamp=time.strftime("%Y-%m-%d %H:%M:%S"),
                gpu_memory_used_mb=used,
                gpu_memory_total_mb=total,
                gpu_memory_pct=round(used / total * 100, 1),
                gpu_utilization_pct=util,
                gpu_temperature=temp,
            )
    except Exception as e:
        print(f"⚠️  无法获取GPU信息: {e}")

    return None


def monitor_memory(
    duration: int = 60,
    interval: float = 2.0,
    label: str = "default",
) -> list:
    """持续监控GPU显存"""
    print(f"\n📊 开始监控GPU显存 (持续{duration}秒, 间隔{interval}秒)")
    print(f"   标签: {label}")
    print("-" * 60)

    snapshots = []
    start = time.time()

    while time.time() - start < duration:
        info = get_gpu_info()
        if info:
            snapshots.append(info)
            elapsed = time.time() - start
            print(
                f"  [{elapsed:6.1f}s] "
                f"VRAM: {info.gpu_memory_used_mb:>6}MB / {info.gpu_memory_total_mb}MB "
                f"({info.gpu_memory_pct:5.1f}%) | "
                f"GPU: {info.gpu_utilization_pct:3d}% | "
                f"🌡️ {info.gpu_temperature}°C"
            )
        time.sleep(interval)

    return snapshots


def run_memory_test(port: int = 8080, model_name: str = "test") -> Optional[MemoryTestResult]:
    """执行完整的显存测试"""
    import requests

    print(f"\n{'='*60}")
    print(f"🧪 显存占用测试: {model_name} (端口:{port})")
    print(f"{'='*60}")

    # 1. 基线 - 初始显存
    print("\n📏 Step 1: 获取基线显存...")
    baseline = get_gpu_info()
    if not baseline:
        print("❌ 无法获取GPU信息")
        return None
    print(f"  基线: {baseline.gpu_memory_used_mb}MB")

    # 2. 检查服务是否运行
    try:
        health = requests.get(f"http://localhost:{port}/health", timeout=5)
        if health.status_code != 200:
            print(f"❌ 服务未就绪 (HTTP {health.status_code})")
            return None
    except requests.exceptions.ConnectionError:
        print(f"❌ 服务未启动（端口 {port}）")
        return None

    # 3. 模型加载后的显存
    print("\n📏 Step 2: 模型加载后显存...")
    loaded = get_gpu_info()
    if loaded:
        print(f"  已加载: {loaded.gpu_memory_used_mb}MB (+{loaded.gpu_memory_used_mb - baseline.gpu_memory_used_mb}MB)")

    # 4. 推理过程中的显存峰值
    print("\n📏 Step 3: 推理过程显存峰值...")
    snapshots = []

    # 发送推理请求并同时监控
    import threading

    peak_mem = [loaded.gpu_memory_used_mb if loaded else 0]

    def monitor_during_inference():
        for _ in range(30):
            info = get_gpu_info()
            if info:
                snapshots.append(info)
                peak_mem[0] = max(peak_mem[0], info.gpu_memory_used_mb)
            time.sleep(0.5)

    monitor_thread = threading.Thread(target=monitor_during_inference, daemon=True)
    monitor_thread.start()

    # 发送长生成请求
    try:
        response = requests.post(
            f"http://localhost:{port}/v1/chat/completions",
            json={
                "model": model_name,
                "messages": [
                    {"role": "user", "content": "请详细介绍机器学习的发展历程，从1950年代到现在，每个时代的关键突破和代表性技术。"}
                ],
                "max_tokens": 1000,
                "temperature": 0.7,
            },
            timeout=120,
        )
        if response.status_code == 200:
            data = response.json()
            tokens = data.get("usage", {}).get("completion_tokens", 0)
            print(f"  推理完成: 生成{tokens}个token")
    except Exception as e:
        print(f"  推理请求异常: {e}")

    monitor_thread.join(timeout=15)

    print(f"  显存峰值: {peak_mem[0]}MB")

    result = MemoryTestResult(
        model=model_name,
        port=port,
        baseline_mb=baseline.gpu_memory_used_mb,
        loaded_mb=loaded.gpu_memory_used_mb if loaded else 0,
        inference_peak_mb=peak_mem[0],
        model_size_mb=(loaded.gpu_memory_used_mb - baseline.gpu_memory_used_mb) if loaded else 0,
        snapshots=[asdict(s) for s in snapshots],
    )

    print(f"\n📊 显存占用总结:")
    print(f"  基线:     {result.baseline_mb:>6}MB")
    print(f"  模型占用: {result.model_size_mb:>6}MB")
    print(f"  推理峰值: {result.inference_peak_mb:>6}MB")
    print(f"  净增加:   {result.inference_peak_mb - result.baseline_mb:>6}MB")

    return result


def main():
    parser = argparse.ArgumentParser(description="GPU显存占用测试")
    parser.add_argument("--port", type=int, default=8080, help="模型服务端口")
    parser.add_argument("--model", default="test", help="模型名称标签")
    parser.add_argument("--monitor", action="store_true", help="仅监控模式")
    parser.add_argument("--duration", type=int, default=60, help="监控持续时间(秒)")
    args = parser.parse_args()

    if args.monitor:
        snapshots = monitor_memory(args.duration, interval=2.0, label=args.model)

        # 保存
        results_dir = Path("results")
        results_dir.mkdir(exist_ok=True)
        timestamp = time.strftime("%Y%m%d_%H%M%S")
        output_file = results_dir / f"memory_monitor_{timestamp}.json"

        with open(output_file, "w") as f:
            json.dump([asdict(s) for s in snapshots], f, indent=2)

        print(f"\n✅ 监控完成，结果保存到: {output_file}")
    else:
        result = run_memory_test(args.port, args.model)
        if result:
            results_dir = Path("results")
            results_dir.mkdir(exist_ok=True)
            timestamp = time.strftime("%Y%m%d_%H%M%S")
            output_file = results_dir / f"memory_test_{timestamp}.json"

            with open(output_file, "w") as f:
                json.dump(asdict(result), f, indent=2, default=str)

            print(f"\n✅ 测试完成，结果保存到: {output_file}")


if __name__ == "__main__":
    main()
