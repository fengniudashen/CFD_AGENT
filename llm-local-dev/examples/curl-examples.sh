#!/usr/bin/env bash
# examples/curl-examples.sh - cURL API调用示例

BASE_URL="http://localhost:8000"
API_KEY="local-dev-key"

echo "=================================================="
echo "🚀 LLM本地API - cURL示例"
echo "=================================================="

# 1. 健康检查
echo ""
echo "📋 1. 健康检查"
echo "--------------------------------------------------"
echo "# LiteLLM Router"
curl -s http://localhost:8000/health | python3 -m json.tool 2>/dev/null || echo "Router未运行"

echo ""
echo "# 模型服务"
curl -s http://localhost:8080/health | python3 -m json.tool 2>/dev/null || echo "模型未运行"

# 2. 基本对话
echo ""
echo "📝 2. 基本对话"
echo "--------------------------------------------------"
curl -s "$BASE_URL/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $API_KEY" \
  -d '{
    "model": "chat",
    "messages": [
      {"role": "user", "content": "你好，请用一句话介绍自己"}
    ],
    "max_tokens": 100,
    "temperature": 0.7
  }' | python3 -m json.tool 2>/dev/null

# 3. 代码生成
echo ""
echo "💻 3. 代码生成"
echo "--------------------------------------------------"
curl -s "$BASE_URL/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $API_KEY" \
  -d '{
    "model": "code",
    "messages": [
      {"role": "user", "content": "写一个Python hello world"}
    ],
    "max_tokens": 200,
    "temperature": 0.3
  }' | python3 -m json.tool 2>/dev/null

# 4. 流式输出
echo ""
echo "🌊 4. 流式输出"
echo "--------------------------------------------------"
curl -s -N "$BASE_URL/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $API_KEY" \
  -d '{
    "model": "chat",
    "messages": [
      {"role": "user", "content": "数到5"}
    ],
    "max_tokens": 50,
    "stream": true
  }'

# 5. 列出模型
echo ""
echo ""
echo "📋 5. 可用模型列表"
echo "--------------------------------------------------"
curl -s "$BASE_URL/v1/models" \
  -H "Authorization: Bearer $API_KEY" | python3 -m json.tool 2>/dev/null

echo ""
echo "=================================================="
echo "✅ 示例完成"
echo "=================================================="
