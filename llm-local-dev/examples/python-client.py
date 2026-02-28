#!/usr/bin/env python3
"""
Python客户端示例
展示各种API调用方式
"""

import os
from openai import OpenAI
from dotenv import load_dotenv

load_dotenv()

# 配置客户端
client = OpenAI(
    base_url=os.getenv("LITELLM_BASE_URL", "http://localhost:8000") + "/v1",
    api_key=os.getenv("LITELLM_API_KEY", "local-dev-key"),
)


def example_basic_chat():
    """基本对话"""
    print("=" * 50)
    print("📝 示例1: 基本对话")
    print("=" * 50)

    response = client.chat.completions.create(
        model="chat",  # 使用别名，路由到 nanbeige-3b-fast
        messages=[
            {"role": "system", "content": "你是一个友好的AI助手。"},
            {"role": "user", "content": "你好，请介绍一下你自己"},
        ],
        temperature=0.7,
        max_tokens=512,
    )

    print(f"回答: {response.choices[0].message.content}")
    print(f"Token统计: 输入={response.usage.prompt_tokens}, 输出={response.usage.completion_tokens}")
    print()


def example_code_generation():
    """代码生成"""
    print("=" * 50)
    print("💻 示例2: 代码生成")
    print("=" * 50)

    response = client.chat.completions.create(
        model="code",  # 路由到 qwen-27b-code
        messages=[
            {"role": "user", "content": "用Python写一个二分查找算法，包含详细注释和类型提示"},
        ],
        temperature=0.3,
        max_tokens=1024,
    )

    print(f"代码:\n{response.choices[0].message.content}")
    print()


def example_streaming():
    """流式输出"""
    print("=" * 50)
    print("🌊 示例3: 流式输出")
    print("=" * 50)

    stream = client.chat.completions.create(
        model="chat",
        messages=[
            {"role": "user", "content": "用三句话介绍Python编程语言"},
        ],
        stream=True,
        max_tokens=256,
    )

    print("回答: ", end="")
    for chunk in stream:
        content = chunk.choices[0].delta.content
        if content:
            print(content, end="", flush=True)
    print("\n")


def example_multi_turn():
    """多轮对话"""
    print("=" * 50)
    print("🔄 示例4: 多轮对话")
    print("=" * 50)

    messages = [
        {"role": "system", "content": "你是一个数学老师。"},
        {"role": "user", "content": "什么是斐波那契数列？"},
    ]

    # 第一轮
    response1 = client.chat.completions.create(
        model="chat",
        messages=messages,
        max_tokens=256,
    )
    assistant_reply = response1.choices[0].message.content
    print(f"Q1: 什么是斐波那契数列？")
    print(f"A1: {assistant_reply[:200]}...")

    # 追加上下文，第二轮
    messages.append({"role": "assistant", "content": assistant_reply})
    messages.append({"role": "user", "content": "请给出前10项"})

    response2 = client.chat.completions.create(
        model="chat",
        messages=messages,
        max_tokens=256,
    )
    print(f"\nQ2: 请给出前10项")
    print(f"A2: {response2.choices[0].message.content}")
    print()


def example_direct_model():
    """直接访问模型（绕过LiteLLM Router）"""
    print("=" * 50)
    print("🎯 示例5: 直接访问模型")
    print("=" * 50)

    direct_client = OpenAI(
        base_url="http://localhost:8080/v1",
        api_key="none",
    )

    response = direct_client.chat.completions.create(
        model="nanbeige-3b-fast",
        messages=[
            {"role": "user", "content": "1+1=?"},
        ],
        max_tokens=50,
    )

    print(f"直接访问回答: {response.choices[0].message.content}")
    print()


def example_list_models():
    """列出可用模型"""
    print("=" * 50)
    print("📋 示例6: 列出可用模型")
    print("=" * 50)

    models = client.models.list()
    for model in models.data:
        print(f"  - {model.id}")
    print()


if __name__ == "__main__":
    print("\n🚀 LLM本地API客户端示例\n")

    examples = [
        ("基本对话", example_basic_chat),
        ("代码生成", example_code_generation),
        ("流式输出", example_streaming),
        ("多轮对话", example_multi_turn),
        ("直接访问", example_direct_model),
        ("模型列表", example_list_models),
    ]

    for name, func in examples:
        try:
            func()
        except Exception as e:
            print(f"❌ {name} 失败: {e}\n")
