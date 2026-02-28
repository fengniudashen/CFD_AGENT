# 测试文档

这是一个用于RAG测试的示例文档。

## llama.cpp GPU层数配置

GPU层数（`n-gpu-layers`）控制模型有多少层在GPU上运行：
- 设置为 `-1` 表示所有层都在GPU上运行
- 设置为 `0` 表示纯CPU推理
- 设置为具体数字如 `35` 表示仅将35层放入GPU

对于小模型（如3B参数），建议设置为-1以获得最快速度。
对于大模型（如27B参数），需要根据显存大小调整。

## LiteLLM Router路由规则

LiteLLM Router支持以下路由策略：
1. **simple-shuffle**: 简单随机路由
2. **least-busy**: 最少繁忙路由
3. **latency-based**: 基于延迟路由

可以通过model_group_alias设置模型别名：
- `chat` -> `nanbeige-3b-fast`
- `code` -> `qwen-27b-code`
- `complex` -> `qwen-35b-fallback`

## 性能优化建议

1. 启用Flash Attention可提升20-30%速度
2. 使用Q4量化KV Cache可节省75%显存
3. 线程数建议设置为物理核心数
4. Batch size影响prompt处理速度
5. 单模型运行避免显存竞争
