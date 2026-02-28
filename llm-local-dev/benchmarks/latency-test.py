#!/usr/bin/env python3
"""
延迟测试
测试指标：首Token延迟(TTFT)、请求延迟、端到端延迟
"""

import time
import json
import argparse
import statistics
import requests
from pathlib import Path
from typing import Optional
from dataclasses import dataclass, asdict


@dataclass
class LatencyResult:
    model: str
    ttft_avg_ms: float  # Time to First Token
    ttft_p50_ms: float
    ttft_p95_ms: float
    ttft_p99_ms: float
    e2e_avg_ms: float  # End-to-End
    e2e_p50_ms: float
    e2e_p95_ms: float
    success_rate: float
    num_runs: int


def percentile(data: list, pct: float) -> float:
    """计算百分位数"""
    if not data:
        return 0.0
    sorted_data = sorted(data)
    index = (len(sorted_data) - 1) * pct / 100
    lower = int(index)
    upper = min(lower + 1, len(sorted_data) - 1)
    weight = index - lower
    return sorted_data[lower] * (1 - weight) + sorted_data[upper] * weight


def measure_ttft(
    base_url: str,
    model_name: str,
    prompt: str,
    max_tokens: int = 50,
) -> Optional[dict]:
    """测量首Token延迟（使用流式输出）"""
    try:
        start = time.time()

        response = requests.post(
            f"{base_url}/chat/completions",
            json={
                "model": model_name,
                "messages": [{"role": "user", "content": prompt}],
                "max_tokens": max_tokens,
                "stream": True,
                "temperature": 0.7,
            },
            stream=True,
            timeout=60,
        )

        first_token_time = None
        token_count = 0

        for line in response.iter_lines():
            if line:
                line_str = line.decode("utf-8")
                if line_str.startswith("data: ") and line_str != "data: [DONE]":
                    if first_token_time is None:
                        first_token_time = (time.time() - start) * 1000  # ms
                    token_count += 1

        total_time = (time.time() - start) * 1000  # ms

        return {
            "ttft_ms": first_token_time or total_time,
            "e2e_ms": total_time,
            "tokens": token_count,
        }
    except requests.exceptions.ConnectionError:
        return None
    except Exception as e:
        return None


def measure_non_stream_latency(
    base_url: str,
    model_name: str,
    prompt: str,
    max_tokens: int = 50,
) -> Optional[dict]:
    """测量非流式请求延迟"""
    try:
        start = time.time()

        response = requests.post(
            f"{base_url}/chat/completions",
            json={
                "model": model_name,
                "messages": [{"role": "user", "content": prompt}],
                "max_tokens": max_tokens,
                "stream": False,
                "temperature": 0.7,
            },
            timeout=60,
        )

        total_time = (time.time() - start) * 1000

        if response.status_code == 200:
            data = response.json()
            tokens = data.get("usage", {}).get("completion_tokens", 0)
            return {
                "e2e_ms": total_time,
                "tokens": tokens,
            }
    except Exception:
        pass
    return None


def run_latency_test(
    base_url: str,
    model_name: str,
    num_runs: int = 20,
    max_tokens: int = 50,
) -> Optional[LatencyResult]:
    """执行完整的延迟测试"""

    print(f"\n{'='*60}")
    print(f"⏱️  延迟测试: {model_name}")
    print(f"📍 API地址: {base_url}")
    print(f"🔄 测试轮数: {num_runs}")
    print(f"{'='*60}")

    # 测试用的短Prompt集
    prompts = [
        "你好",
        "1+1等于几？",
        "今天天气如何？",
        "请说一个笑话",
        "什么是AI？",
    ]

    ttft_values = []
    e2e_values = []
    success_count = 0

    # 预热
    print("\n🔥 预热中...")
    measure_ttft(base_url, model_name, "hi", max_tokens=5)
    time.sleep(1)

    print("\n📏 开始测试...")
    for i in range(num_runs):
        prompt = prompts[i % len(prompts)]

        result = measure_ttft(base_url, model_name, prompt, max_tokens)

        if result:
            ttft_values.append(result["ttft_ms"])
            e2e_values.append(result["e2e_ms"])
            success_count += 1

            print(
                f"  [{i+1:3d}/{num_runs}] "
                f"TTFT: {result['ttft_ms']:7.1f}ms | "
                f"E2E: {result['e2e_ms']:8.1f}ms | "
                f"Tokens: {result['tokens']}"
            )
        else:
            print(f"  [{i+1:3d}/{num_runs}] ❌ 失败")

        # 短暂间隔避免压力过大
        time.sleep(0.2)

    if not ttft_values:
        print("❌ 所有测试均失败")
        return None

    result = LatencyResult(
        model=model_name,
        ttft_avg_ms=statistics.mean(ttft_values),
        ttft_p50_ms=percentile(ttft_values, 50),
        ttft_p95_ms=percentile(ttft_values, 95),
        ttft_p99_ms=percentile(ttft_values, 99),
        e2e_avg_ms=statistics.mean(e2e_values),
        e2e_p50_ms=percentile(e2e_values, 50),
        e2e_p95_ms=percentile(e2e_values, 95),
        success_rate=success_count / num_runs * 100,
        num_runs=num_runs,
    )

    print(f"\n📊 延迟测试结果:")
    print(f"  首Token延迟 (TTFT):")
    print(f"    平均:  {result.ttft_avg_ms:8.1f}ms")
    print(f"    P50:   {result.ttft_p50_ms:8.1f}ms")
    print(f"    P95:   {result.ttft_p95_ms:8.1f}ms")
    print(f"    P99:   {result.ttft_p99_ms:8.1f}ms")
    print(f"  端到端延迟 (E2E):")
    print(f"    平均:  {result.e2e_avg_ms:8.1f}ms")
    print(f"    P50:   {result.e2e_p50_ms:8.1f}ms")
    print(f"    P95:   {result.e2e_p95_ms:8.1f}ms")
    print(f"  成功率: {result.success_rate:.1f}%")

    return result


def main():
    parser = argparse.ArgumentParser(description="LLM延迟测试")
    parser.add_argument("--url", default="http://localhost:8080/v1", help="API地址")
    parser.add_argument("--model", default="nanbeige-3b-fast", help="模型名称")
    parser.add_argument("--runs", type=int, default=20, help="测试轮数")
    parser.add_argument("--max-tokens", type=int, default=50, help="最大输出Token")
    args = parser.parse_args()

    result = run_latency_test(
        args.url, args.model, args.runs, args.max_tokens
    )

    if result:
        results_dir = Path("results")
        results_dir.mkdir(exist_ok=True)

        timestamp = time.strftime("%Y%m%d_%H%M%S")
        output_file = results_dir / f"latency_{timestamp}.json"

        with open(output_file, "w", encoding="utf-8") as f:
            json.dump(asdict(result), f, indent=2, ensure_ascii=False)

        print(f"\n✅ 结果已保存到: {output_file}")


if __name__ == "__main__":
    main()
