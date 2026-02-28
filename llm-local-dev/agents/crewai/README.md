# CrewAI 多Agent协作示例

## 概述

本示例展示如何使用CrewAI框架构建多Agent协作流水线，通过LiteLLM Router自动路由到本地不同模型。

## 架构

```
用户需求 → Tech Lead(规划) → Senior Dev(编码) → Reviewer(审查) → 最终结果
               ↓                    ↓                  ↓
          qwen-35b-fallback    qwen-27b-code      qwen-27b-code
```

## 快速开始

```bash
# 1. 安装依赖
pip install -r requirements.txt

# 2. 确保LiteLLM Router正在运行
curl http://localhost:8000/health

# 3. 确保所需模型已启动
# qwen-27b-code 和 qwen-35b-fallback

# 4. 运行示例
python crew_example.py
```

## 自定义Agent

可以修改 `crew_example.py` 中的:
- Agent角色和目标
- Task描述和预期输出
- LLM模型选择（通过model参数）
- 执行流程（sequential / hierarchical）

## 模型映射

| Agent | 模型 | 原因 |
|-------|------|------|
| Tech Lead | qwen-35b-fallback | 需要强推理能力 |
| Developer | qwen-27b-code | 代码生成优化 |
| Reviewer | qwen-27b-code | 代码理解能力 |

## 注意事项

- 多Agent场景会依次加载多个模型，注意显存管理
- 建议先单独测试每个模型是否正常工作
- CrewAI的verbose模式可以观察Agent间的交互过程
