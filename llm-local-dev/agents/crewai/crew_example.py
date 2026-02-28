#!/usr/bin/env python3
"""
CrewAI多Agent协作示例
场景：代码生成任务（规划 -> 编码 -> 审查）
"""

import os
from dotenv import load_dotenv
from crewai import Agent, Task, Crew, Process
from langchain_openai import ChatOpenAI

# 加载环境变量
load_dotenv()

# 配置LLM（通过LiteLLM Router）
base_url = os.getenv("LITELLM_BASE_URL", "http://127.0.0.1:8000")
api_key = os.getenv("LITELLM_API_KEY", "local-dev-key")

# 规划Agent（使用兜底模型）
planner_llm = ChatOpenAI(
    base_url=f"{base_url}/v1",
    api_key=api_key,
    model="qwen-35b-fallback",
    temperature=0.7,
)

# 编码Agent（使用代码专用模型）
coder_llm = ChatOpenAI(
    base_url=f"{base_url}/v1",
    api_key=api_key,
    model="qwen-27b-code",
    temperature=0.3,
)

# 审查Agent（使用代码模型）
reviewer_llm = ChatOpenAI(
    base_url=f"{base_url}/v1",
    api_key=api_key,
    model="qwen-27b-code",
    temperature=0.2,
)

# 定义Agents
planner = Agent(
    role="Tech Lead",
    goal="将复杂需求拆解为可执行的开发步骤",
    backstory="10年软件架构经验，擅长系统设计和任务分解",
    llm=planner_llm,
    verbose=True,
)

coder = Agent(
    role="Senior Developer",
    goal="编写高质量、可维护的Python代码",
    backstory="精通Python和软件工程最佳实践",
    llm=coder_llm,
    verbose=True,
)

reviewer = Agent(
    role="Code Reviewer",
    goal="审查代码质量、性能和安全性",
    backstory="代码审查专家，关注细节和潜在问题",
    llm=reviewer_llm,
    verbose=True,
)

# 定义Tasks
task1 = Task(
    description="""
    需求：开发一个命令行工具，用于批量重命名文件
    功能：
    1. 支持正则表达式匹配
    2. 支持预览模式
    3. 支持撤销操作

    请输出：
    - 功能清单
    - 技术选型
    - 开发步骤
    """,
    agent=planner,
    expected_output="详细的技术方案和开发计划",
)

task2 = Task(
    description="""
    根据规划方案，实现Python脚本
    要求：
    - 完整的代码实现
    - 异常处理
    - 命令行参数解析
    - 单元测试用例
    """,
    agent=coder,
    expected_output="完整的Python代码和测试用例",
)

task3 = Task(
    description="""
    审查代码实现，检查：
    - 代码风格和可读性
    - 错误处理是否完善
    - 性能优化建议
    - 安全性问题

    输出改进建议和最终评分
    """,
    agent=reviewer,
    expected_output="代码审查报告和改进建议",
)

# 创建Crew
crew = Crew(
    agents=[planner, coder, reviewer],
    tasks=[task1, task2, task3],
    process=Process.sequential,
    verbose=2,
)

# 执行
if __name__ == "__main__":
    print("🚀 启动多Agent协作...")
    print(f"📍 LiteLLM Router: {base_url}")
    print()

    result = crew.kickoff()

    print()
    print("=" * 60)
    print("✅ 任务完成！")
    print("=" * 60)
    print(result)
