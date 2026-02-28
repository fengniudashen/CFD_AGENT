#!/usr/bin/env python3
"""
LLM性能基准测试
测试指标：Token速度、首Token延迟、吞吐量
"""

import time
import requests
import json
import statistics
import argparse
from typing import Optional
from dataclasses import dataclass, asdict
from pathlib import Path


@dataclass
class BenchmarkResult:
    model: str
    avg_speed: float
    max_speed: float
    min_speed: float
    std_dev: float
    first_token_latency: float
    total_tokens: int
    success_rate: float


def test_model_speed(
    base_url: str,
    model_name: str,
    prompt: str,
    num_runs: int = 5,
    max_tokens: int = 500,
) -> Optional[BenchmarkResult]:
    """测试单个模型的token生成速度"""

    print(f"\n{'='*60}")
    print(f"🧪 测试模型: {model_name}")
    print(f"📍 API地址: {base_url}")
    print(f"🔄 测试轮数: {num_runs}")
    print(f"📝 Prompt长度: {len(prompt)} 字符")
    print(f"{'='*60}")

    speeds = []
    latencies = []
    total_tokens_generated = 0
    success_count = 0

    for i in range(num_runs):
        try:
            start_time = time.time()

            response = requests.post(
                f"{base_url}/chat/completions",
                json={
                    "model": model_name,
                    "messages": [{"role": "user", "content": prompt}],
                    "max_tokens": max_tokens,
                    "stream": False,
                    "temperature": 0.7,
                },
                timeout=120,
            )

            elapsed = time.time() - start_time

            if response.status_code == 200:
                data = response.json()
                tokens = data.get("usage", {}).get("completion_tokens", 0)
                prompt_tokens = data.get("usage", {}).get("prompt_tokens", 0)
                speed = tokens / elapsed if elapsed > 0 else 0

                speeds.append(speed)
                latencies.append(elapsed)
                total_tokens_generated += tokens
                success_count += 1

                print(
                    f"  ✅ 第{i+1}轮: "
                    f"输入:{prompt_tokens}t 输出:{tokens}t / "
                    f"{elapsed:.2f}s = {speed:.2f} t/s"
                )
            else:
                print(f"  ❌ 第{i+1}轮失败: HTTP {response.status_code}")
                try:
                    error = response.json().get("error", {}).get("message", "")
                    print(f"     错误: {error[:100]}")
                except Exception:
                    pass

        except requests.exceptions.Timeout:
            print(f"  ⏱️ 第{i+1}轮超时")
        except requests.exceptions.ConnectionError:
            print(f"  🔌 第{i+1}轮连接失败（服务未启动？）")
            break
        except Exception as e:
            print(f"  ❌ 第{i+1}轮异常: {e}")

    # 计算统计结果
    if speeds:
        result = BenchmarkResult(
            model=model_name,
            avg_speed=statistics.mean(speeds),
            max_speed=max(speeds),
            min_speed=min(speeds),
            std_dev=statistics.stdev(speeds) if len(speeds) > 1 else 0,
            first_token_latency=statistics.mean(latencies),
            total_tokens=total_tokens_generated,
            success_rate=success_count / num_runs * 100,
        )

        print(f"\n📊 统计结果:")
        print(f"  平均速度: {result.avg_speed:.2f} t/s")
        print(f"  最快速度: {result.max_speed:.2f} t/s")
        print(f"  最慢速度: {result.min_speed:.2f} t/s")
        print(f"  标准差:   {result.std_dev:.2f}")
        print(f"  平均延迟: {result.first_token_latency:.2f}s")
        print(f"  成功率:   {result.success_rate:.1f}%")

        return result
    else:
        print("❌ 所有测试均失败")
        return None


def test_streaming_speed(
    base_url: str,
    model_name: str,
    prompt: str,
    max_tokens: int = 200,
) -> Optional[dict]:
    """测试流式输出的首Token延迟"""

    print(f"\n⚡ 流式首Token延迟测试: {model_name}")

    try:
        start_time = time.time()
        first_token_time = None
        token_count = 0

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
            timeout=120,
        )

        for line in response.iter_lines():
            if line:
                line_str = line.decode("utf-8")
                if line_str.startswith("data: ") and line_str != "data: [DONE]":
                    if first_token_time is None:
                        first_token_time = time.time() - start_time
                    token_count += 1

        total_time = time.time() - start_time
        gen_speed = token_count / total_time if total_time > 0 else 0

        result = {
            "first_token_latency": first_token_time or 0,
            "total_time": total_time,
            "token_count": token_count,
            "speed": gen_speed,
        }

        print(f"  首Token延迟: {result['first_token_latency']:.3f}s")
        print(f"  总耗时: {result['total_time']:.2f}s")
        print(f"  Token数: {result['token_count']}")
        print(f"  生成速度: {result['speed']:.2f} t/s")

        return result
    except Exception as e:
        print(f"  ❌ 流式测试失败: {e}")
        return None


def main():
    parser = argparse.ArgumentParser(description="LLM性能基准测试")
    parser.add_argument("--url", default="http://localhost:8080/v1", help="API地址")
    parser.add_argument("--model", default=None, help="模型名称")
    parser.add_argument("--runs", type=int, default=5, help="测试轮数")
    parser.add_argument("--max-tokens", type=int, default=500, help="最大输出Token数")
    parser.add_argument("--stream", action="store_true", help="同时测试流式输出")
    args = parser.parse_args()

    # 测试配置
    tests = [
        {
            "name": "Nanbeige-3B-Fast (日常对话)",
            "url": "http://localhost:8080/v1",
            "prompt": "请用Python写一个快速排序算法，包含详细注释",
        },
        {
            "name": "Qwen-27B-Code (代码场景)",
            "url": "http://localhost:8081/v1",
            "prompt": (
                "请优化这段Python代码并解释改进点：\n\n"
                "def bubble_sort(arr):\n"
                "    n = len(arr)\n"
                "    for i in range(n):\n"
                "        for j in range(0, n-i-1):\n"
                "            if arr[j] > arr[j+1]:\n"
                "                arr[j], arr[j+1] = arr[j+1], arr[j]\n"
                "    return arr"
            ),
        },
    ]

    # 如果指定了单个模型
    if args.model:
        tests = [
            {
                "name": args.model,
                "url": args.url,
                "prompt": "请用Python写一个快速排序算法，包含详细注释",
            }
        ]

    print("\n" + "=" * 60)
    print("🚀 LLM性能基准测试")
    print("=" * 60)

    results = []
    for test in tests:
        try:
            result = test_model_speed(
                test["url"],
                test["name"],
                test["prompt"],
                num_runs=args.runs,
                max_tokens=args.max_tokens,
            )
            if result:
                results.append(result)

            # 流式测试
            if args.stream:
                test_streaming_speed(
                    test["url"],
                    test["name"],
                    test["prompt"],
                    max_tokens=200,
                )
        except Exception as e:
            print(f"❌ 测试 {test['name']} 失败: {e}")

    # 保存结果
    if results:
        results_dir = Path("results")
        results_dir.mkdir(exist_ok=True)

        timestamp = time.strftime("%Y%m%d_%H%M%S")
        output_file = results_dir / f"benchmark_{timestamp}.json"

        with open(output_file, "w", encoding="utf-8") as f:
            json.dump([asdict(r) for r in results], f, indent=2, ensure_ascii=False)

        print(f"\n✅ 测试完成，结果已保存到: {output_file}")

    # 对比表格
    if len(results) > 1:
        print("\n📊 模型对比:")
        print(f"{'模型':<30} {'平均速度':>10} {'最快':>10} {'成功率':>8}")
        print("-" * 62)
        for r in results:
            print(
                f"{r.model:<30} {r.avg_speed:>8.2f}t/s {r.max_speed:>8.2f}t/s {r.success_rate:>6.1f}%"
            )

    print("\n" + "=" * 60)


if __name__ == "__main__":
    main()
