#!/usr/bin/env python3
"""
MiroFlow 深度搜索示例
场景：利用本地LLM进行多步搜索和推理
"""

import os
import json
import time
from typing import List, Dict, Optional
from dataclasses import dataclass, field
from dotenv import load_dotenv
import httpx

load_dotenv()

BASE_URL = os.getenv("LITELLM_BASE_URL", "http://127.0.0.1:8000")
API_KEY = os.getenv("LITELLM_API_KEY", "local-dev-key")


@dataclass
class SearchResult:
    """搜索结果"""
    query: str
    answer: str
    sources: List[str] = field(default_factory=list)
    confidence: float = 0.0
    reasoning_steps: List[str] = field(default_factory=list)


class DeepSearchAgent:
    """深度搜索Agent - 多步推理 + 自我验证"""

    def __init__(
        self,
        model: str = "nanbeige-3b-fast",
        max_depth: int = 3,
        temperature: float = 0.7,
    ):
        self.model = model
        self.max_depth = max_depth
        self.temperature = temperature
        self.client = httpx.Client(
            base_url=BASE_URL,
            headers={
                "Authorization": f"Bearer {API_KEY}",
                "Content-Type": "application/json",
            },
            timeout=120.0,
        )

    def _chat(self, messages: List[Dict], max_tokens: int = 1024) -> str:
        """调用LLM API"""
        response = self.client.post(
            "/v1/chat/completions",
            json={
                "model": self.model,
                "messages": messages,
                "max_tokens": max_tokens,
                "temperature": self.temperature,
            },
        )
        response.raise_for_status()
        return response.json()["choices"][0]["message"]["content"]

    def decompose_query(self, query: str) -> List[str]:
        """将复杂问题分解为子问题"""
        print(f"🔍 分解问题: {query}")

        messages = [
            {
                "role": "system",
                "content": "你是一个问题分析专家。请将用户的复杂问题分解为2-4个更具体的子问题。"
                "以JSON数组格式输出子问题列表，例如: [\"子问题1\", \"子问题2\"]",
            },
            {"role": "user", "content": f"请分解以下问题：\n{query}"},
        ]

        result = self._chat(messages, max_tokens=512)

        # 尝试解析JSON
        try:
            # 提取JSON部分
            start = result.find("[")
            end = result.rfind("]") + 1
            if start >= 0 and end > start:
                sub_queries = json.loads(result[start:end])
                return sub_queries
        except (json.JSONDecodeError, ValueError):
            pass

        # 回退：将结果按行分割
        return [line.strip("- ").strip() for line in result.strip().split("\n") if line.strip()]

    def search_step(self, query: str, context: str = "") -> str:
        """执行一步搜索推理"""
        messages = [
            {
                "role": "system",
                "content": "你是一个知识渊博的研究助手。请根据问题和已有上下文，提供详细准确的回答。"
                "如果信息不足，请明确指出需要进一步了解的方面。",
            },
        ]

        if context:
            messages.append(
                {"role": "user", "content": f"已有上下文:\n{context}\n\n问题: {query}"}
            )
        else:
            messages.append({"role": "user", "content": query})

        return self._chat(messages, max_tokens=1024)

    def verify_answer(self, query: str, answer: str) -> tuple[bool, str]:
        """自我验证答案质量"""
        messages = [
            {
                "role": "system",
                "content": "你是一个严谨的答案审核员。请评估以下回答是否完整、准确地回答了问题。"
                "输出格式：第一行写PASS或FAIL，后面写评语。",
            },
            {
                "role": "user",
                "content": f"问题: {query}\n\n回答: {answer}\n\n请评估这个回答的质量。",
            },
        ]

        result = self._chat(messages, max_tokens=256)
        is_pass = result.strip().upper().startswith("PASS")
        return is_pass, result

    def deep_search(self, query: str) -> SearchResult:
        """执行深度搜索"""
        print(f"\n{'='*60}")
        print(f"🚀 深度搜索: {query}")
        print(f"{'='*60}")

        start_time = time.time()
        reasoning_steps = []

        # Step 1: 分解问题
        sub_queries = self.decompose_query(query)
        reasoning_steps.append(f"分解为 {len(sub_queries)} 个子问题")

        print(f"\n📋 子问题:")
        for i, sq in enumerate(sub_queries, 1):
            print(f"  {i}. {sq}")

        # Step 2: 逐步搜索推理
        accumulated_context = ""
        for depth in range(min(self.max_depth, len(sub_queries))):
            sq = sub_queries[depth]
            print(f"\n🔎 搜索 [{depth+1}/{len(sub_queries)}]: {sq}")

            step_result = self.search_step(sq, accumulated_context)
            accumulated_context += f"\n\n--- 关于 '{sq}' 的信息 ---\n{step_result}"
            reasoning_steps.append(f"已回答: {sq[:50]}...")

            print(f"  📝 获取到 {len(step_result)} 字符的信息")

        # Step 3: 综合总结
        print(f"\n📊 综合总结...")
        final_messages = [
            {
                "role": "system",
                "content": "请根据以下研究笔记，综合回答用户的原始问题。要求回答完整、有条理、有深度。",
            },
            {
                "role": "user",
                "content": f"原始问题: {query}\n\n研究笔记:\n{accumulated_context}",
            },
        ]
        final_answer = self._chat(final_messages, max_tokens=2048)
        reasoning_steps.append("综合总结完成")

        # Step 4: 自我验证
        print(f"\n✅ 验证答案...")
        is_valid, verification = self.verify_answer(query, final_answer)
        reasoning_steps.append(f"验证结果: {'通过' if is_valid else '未通过'}")

        if not is_valid:
            print(f"  ⚠️  验证未通过，尝试补充...")
            # 重新生成更完善的答案
            refine_messages = [
                {
                    "role": "system",
                    "content": "请根据审核意见改进你的回答。",
                },
                {
                    "role": "user",
                    "content": f"问题: {query}\n\n原始回答: {final_answer}\n\n审核意见: {verification}\n\n请改进回答。",
                },
            ]
            final_answer = self._chat(refine_messages, max_tokens=2048)
            reasoning_steps.append("答案已改进")

        elapsed = time.time() - start_time

        result = SearchResult(
            query=query,
            answer=final_answer,
            sources=[f"sub_query_{i+1}" for i in range(len(sub_queries))],
            confidence=0.8 if is_valid else 0.5,
            reasoning_steps=reasoning_steps,
        )

        print(f"\n{'='*60}")
        print(f"✅ 搜索完成 (耗时: {elapsed:.1f}s)")
        print(f"📊 置信度: {result.confidence:.0%}")
        print(f"📝 推理步骤: {len(reasoning_steps)}")
        print(f"{'='*60}")
        print(f"\n💡 回答:\n{final_answer}")

        return result


if __name__ == "__main__":
    agent = DeepSearchAgent(
        model="nanbeige-3b-fast",
        max_depth=3,
        temperature=0.7,
    )

    # 测试深度搜索
    test_queries = [
        "本地部署大语言模型有哪些关键的性能优化策略？",
        "比较llama.cpp和vLLM在不同场景下的优劣势",
    ]

    for q in test_queries:
        try:
            result = agent.deep_search(q)
            print(f"\n\n{'='*80}\n")
        except Exception as e:
            print(f"❌ 搜索失败: {e}")
