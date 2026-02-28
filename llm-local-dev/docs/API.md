# API 使用说明

## 概述

所有模型服务均提供 OpenAI 兼容的 API 接口。建议通过 LiteLLM Router（端口8000）统一访问。

---

## 基础端点

### 统一入口（推荐）
- **地址**: `http://localhost:8000`
- **认证**: `Authorization: Bearer local-dev-key`

### 直接访问模型
| 模型 | 地址 |
|------|------|
| Nanbeige-3B-Fast | `http://localhost:8080/v1` |
| Qwen-27B-Code | `http://localhost:8081/v1` |
| Qwen-35B-Fallback | `http://localhost:8082/v1` |
| Nanbeige-3B-Deep | `http://localhost:8090/v1` |

---

## Chat Completions

### 基本请求

```bash
curl http://localhost:8000/v1/chat/completions \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer local-dev-key" \
  -d '{
    "model": "nanbeige-3b-fast",
    "messages": [
      {"role": "system", "content": "你是一个有帮助的助手。"},
      {"role": "user", "content": "你好！"}
    ],
    "temperature": 0.7,
    "max_tokens": 1024
  }'
```

### 使用模型别名

```bash
# 日常对话
curl http://localhost:8000/v1/chat/completions \
  -d '{"model": "chat", "messages": [{"role": "user", "content": "你好"}]}'

# 代码生成
curl http://localhost:8000/v1/chat/completions \
  -d '{"model": "code", "messages": [{"role": "user", "content": "写一个排序算法"}]}'

# 复杂推理
curl http://localhost:8000/v1/chat/completions \
  -d '{"model": "complex", "messages": [{"role": "user", "content": "分析这段代码"}]}'
```

### 流式输出

```bash
curl http://localhost:8000/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "chat",
    "messages": [{"role": "user", "content": "讲一个故事"}],
    "stream": true
  }'
```

---

## Python SDK

### 安装

```bash
pip install openai
```

### 使用

```python
from openai import OpenAI

client = OpenAI(
    base_url="http://localhost:8000/v1",
    api_key="local-dev-key",
)

# 同步请求
response = client.chat.completions.create(
    model="chat",
    messages=[
        {"role": "user", "content": "你好"}
    ],
    temperature=0.7,
    max_tokens=1024,
)
print(response.choices[0].message.content)

# 流式输出
stream = client.chat.completions.create(
    model="chat",
    messages=[{"role": "user", "content": "讲一个故事"}],
    stream=True,
)
for chunk in stream:
    if chunk.choices[0].delta.content:
        print(chunk.choices[0].delta.content, end="", flush=True)
```

### 异步使用

```python
from openai import AsyncOpenAI
import asyncio

client = AsyncOpenAI(
    base_url="http://localhost:8000/v1",
    api_key="local-dev-key",
)

async def main():
    response = await client.chat.completions.create(
        model="code",
        messages=[{"role": "user", "content": "写一个快排"}],
    )
    print(response.choices[0].message.content)

asyncio.run(main())
```

---

## 健康检查

```bash
# 检查模型服务
curl http://localhost:8080/health

# 检查LiteLLM Router
curl http://localhost:8000/health

# 获取模型列表
curl http://localhost:8000/v1/models \
  -H "Authorization: Bearer local-dev-key"
```

---

## 请求参数

| 参数 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| model | string | 必填 | 模型名称或别名 |
| messages | array | 必填 | 对话消息列表 |
| temperature | float | 0.7 | 采样温度 (0-2) |
| top_p | float | 0.95 | 核采样参数 |
| max_tokens | int | 1024 | 最大生成Token数 |
| stream | bool | false | 是否流式输出 |
| stop | array | null | 停止词列表 |
| presence_penalty | float | 0 | 存在惩罚 |
| frequency_penalty | float | 0 | 频率惩罚 |

---

## 错误处理

| HTTP状态码 | 含义 |
|-----------|------|
| 200 | 成功 |
| 400 | 请求参数错误 |
| 401 | 认证失败 |
| 404 | 模型不存在 |
| 429 | 请求过多 |
| 500 | 服务器内部错误 |
| 503 | 模型未加载 |

```json
{
  "error": {
    "message": "Model not found",
    "type": "invalid_request_error",
    "code": "model_not_found"
  }
}
```
