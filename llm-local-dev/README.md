# 🚀 本地AI开发环境完整部署指南 v2.0

> **硬件配置**: AMD Ryzen 9 9950X (16核32线程) + 128GB DDR5 + NVIDIA RTX A4500 20GB  
> **核心目标**: 单会话极致速度 + 按需模型切换 + 本地全私有 + 开发友好

---

## 🎯 项目特性

### 核心优势
- ⚡ **极致速度**: Nanbeige-3B达到60-90 tokens/s（GPU全加载）
- 🔒 **完全私有**: 零云依赖，数据不出机器
- 🎯 **智能路由**: LiteLLM自动根据任务类型切换模型
- 🔄 **按需加载**: 避免同时加载所有模型，节省显存
- 📊 **实时监控**: GPU/CPU/内存/Token速度可视化
- 🛠️ **开箱即用**: 一键部署脚本，完整错误处理

### 技术栈
- **推理引擎**: llama.cpp (GGUF) + vLLM (BF16可选)
- **路由层**: LiteLLM Router (OpenAI兼容API)
- **Agent框架**: CrewAI + OpenHands + LlamaIndex + MiroFlow
- **可视化**: llama.cpp官方Web UI + 自定义监控面板

---

## 📁 目录结构

```
llm-local-dev/
├── README.md                        # 本文档
├── .env                             # 环境变量
├── .gitignore                       # Git忽略规则
├── requirements.txt                 # Python全局依赖
├── pyproject.toml                   # Python项目配置
│
├── models/                          # 模型文件目录（需手动下载）
│
├── configs/                         # 配置文件
│   ├── nanbeige-3b-fast.json        # Nanbeige-3B配置
│   ├── qwen-27b-code.json           # Qwen-27B配置
│   ├── qwen-35b-fallback.json       # Qwen-35B配置
│   └── litellm-router.yaml          # LiteLLM路由配置
│
├── scripts/                         # 核心脚本
│   ├── install.sh                   # 环境安装
│   ├── compile-llama.sh             # 编译llama.cpp
│   ├── start-model.sh               # 启动模型
│   ├── stop-model.sh                # 停止模型
│   ├── switch-model.sh              # 快速切换模型
│   ├── start-litellm.sh             # 启动路由服务
│   ├── monitor.sh                   # 实时监控
│   ├── deploy.sh                    # 一键部署
│   ├── convert-to-gguf.sh           # 模型格式转换
│   └── health-check.sh              # 健康检查
│
├── services/                        # systemd服务文件
│   ├── nanbeige-fast.service
│   ├── litellm-router.service
│   └── install-services.sh
│
├── agents/                          # Agent应用示例
│   ├── crewai/                      # CrewAI多Agent协作
│   ├── openhands/                   # OpenHands集成
│   ├── llamaindex/                  # LlamaIndex RAG
│   └── miroflow/                    # 深度搜索Agent
│
├── benchmarks/                      # 性能测试
│   ├── speed-test.py                # Token速度测试
│   ├── memory-test.py               # 显存占用测试
│   └── latency-test.py              # 延迟测试
│
├── web-ui/                          # 自定义Web监控面板
│   ├── app.py
│   ├── templates/dashboard.html
│   └── static/style.css
│
├── docs/                            # 文档
│   ├── API.md                       # API使用说明
│   ├── PERFORMANCE.md               # 性能优化指南
│   ├── TROUBLESHOOTING.md           # 故障排查
│   ├── WINDOWS.md                   # Windows部署指南
│   └── MODELS.md                    # 模型选择与转换
│
├── examples/                        # API调用示例
│   ├── python-client.py
│   ├── curl-examples.sh
│   └── postman-collection.json
│
└── logs/                            # 日志目录（自动创建）
```

---

## 🚀 快速开始

### 完整部署流程

```bash
# 1. 克隆仓库
git clone <your-repo>
cd llm-local-dev

# 2. 一键部署（安装依赖 + 编译 + 启动）
chmod +x scripts/*.sh
./scripts/deploy.sh

# 或者分步执行：
./scripts/install.sh          # 安装依赖
./scripts/compile-llama.sh    # 编译llama.cpp

# 3. 下载模型（手动放入models/目录）

# 4. 启动服务
./scripts/start-model.sh nanbeige-3b-fast
./scripts/start-litellm.sh

# 5. 验证
./scripts/health-check.sh

# 6. 使用
curl http://localhost:8000/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model": "chat", "messages": [{"role": "user", "content": "你好"}]}'
```

### API调用示例

```python
import openai

client = openai.OpenAI(
    base_url="http://localhost:8000/v1",
    api_key="local-dev-key"
)

# 日常对话
response = client.chat.completions.create(
    model="chat",
    messages=[{"role": "user", "content": "你好"}]
)
print(response.choices[0].message.content)

# 代码生成
response = client.chat.completions.create(
    model="code",
    messages=[{"role": "user", "content": "写一个快速排序"}]
)
print(response.choices[0].message.content)
```

### 服务管理

```bash
./scripts/monitor.sh                                    # 监控面板
./scripts/switch-model.sh nanbeige-3b-fast qwen-27b-code  # 切换模型
./scripts/stop-model.sh all                              # 停止所有
```

---

## 📚 文档目录

| 文档 | 说明 |
|------|------|
| [API使用说明](docs/API.md) | 完整API接口文档和调用示例 |
| [性能优化指南](docs/PERFORMANCE.md) | GPU/CPU/显存优化策略 |
| [模型选择与转换](docs/MODELS.md) | 模型下载、量化格式、转换方法 |
| [Windows部署指南](docs/WINDOWS.md) | Windows原生和WSL2部署 |
| [故障排查手册](docs/TROUBLESHOOTING.md) | 常见问题和解决方案 |

---

## 📄 许可证

MIT License

---

## 🙏 致谢

- [llama.cpp](https://github.com/ggerganov/llama.cpp) - 高性能推理引擎
- [LiteLLM](https://github.com/BerriAI/litellm) - 统一LLM API
- [CrewAI](https://github.com/joaomdmoura/crewAI) - 多Agent框架
- [LlamaIndex](https://github.com/run-llama/llama_index) - RAG框架
