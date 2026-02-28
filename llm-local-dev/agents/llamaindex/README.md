# LlamaIndex RAG 示例

## 概述

使用 LlamaIndex 构建本地 RAG（检索增强生成）系统，支持中文文档问答。

## 架构

```
文档目录 → 文本分块 → BGE Embedding → 向量索引 → 查询引擎
                                                      ↓
                                              Nanbeige-3B (生成回答)
```

## 快速开始

```bash
# 1. 安装依赖
pip install -r requirements.txt

# 2. 放入测试文档
cp ../../README.md docs/

# 3. 运行默认测试
python rag_example.py

# 4. 交互式问答
python rag_example.py --interactive

# 5. 单次查询
python rag_example.py --query "如何优化模型速度？"

# 6. 强制重建索引
python rag_example.py --rebuild --interactive
```

## 配置说明

| 参数 | 默认值 | 说明 |
|------|--------|------|
| Embedding | bge-small-zh-v1.5 | 中文优化的小型embedding模型 |
| chunk_size | 512 | 文本分块大小 |
| chunk_overlap | 50 | 分块重叠 |
| top_k | 3 | 检索相似文档数 |

## 注意事项

- Embedding模型首次运行会自动下载（约100MB）
- Embedding在CPU上运行，不占用GPU资源
- 索引建好后会缓存到 `storage/` 目录
- 支持 .txt, .md, .pdf 等多种文档格式
