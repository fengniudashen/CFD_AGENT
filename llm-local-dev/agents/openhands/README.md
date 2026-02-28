# OpenHands 集成配置

## 概述

OpenHands（原OpenDevin）是一个AI驱动的软件开发Agent，可以与本地LLM服务集成。

## 配置

将 `config.toml` 复制到OpenHands项目根目录即可使用。

## 安装OpenHands

```bash
# 克隆OpenHands
git clone https://github.com/All-Hands-AI/OpenHands.git
cd OpenHands

# 复制配置
cp /path/to/llm-local-dev/agents/openhands/config.toml .

# 启动（需要Docker）
docker compose up -d
```

## 使用

1. 确保LiteLLM Router正在运行（端口8000）
2. 启动OpenHands
3. 在Web界面中使用本地模型

## 注意事项

- OpenHands需要Docker环境
- 建议使用 qwen-27b-code 模型以获得最佳代码生成效果
- 如遇到超时，可调大 `timeout` 参数
