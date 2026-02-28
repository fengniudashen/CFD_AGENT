#!/usr/bin/env python3
"""
LlamaIndex本地RAG示例
场景：文档知识库问答
"""

import os
from pathlib import Path
from dotenv import load_dotenv
from llama_index.core import (
    VectorStoreIndex,
    SimpleDirectoryReader,
    Settings,
    StorageContext,
    load_index_from_storage,
)
from llama_index.embeddings.huggingface import HuggingFaceEmbedding
from llama_index.llms.openai import OpenAI

# 加载环境变量
load_dotenv()

# 配置
base_url = os.getenv("LITELLM_BASE_URL", "http://127.0.0.1:8000")
api_key = os.getenv("LITELLM_API_KEY", "local-dev-key")

# LLM配置（使用主力模型）
llm = OpenAI(
    model="nanbeige-3b-fast",
    api_base=f"{base_url}/v1",
    api_key=api_key,
    temperature=0.3,
)

# Embedding模型（CPU运行，避免抢占GPU）
# 优先使用本地离线模型，fallback到在线下载
_local_emb_path = os.getenv(
    "EMBEDDING_MODEL",
    r"D:\llm-local-dev\embeddings\bge-small-zh-v1.5"
)
_emb_model_name = _local_emb_path if Path(_local_emb_path).exists() else "BAAI/bge-small-zh-v1.5"
embed_model = HuggingFaceEmbedding(
    model_name=_emb_model_name,  # 中文优化
    cache_folder="./cache",
)

# 全局配置
Settings.llm = llm
Settings.embed_model = embed_model
Settings.chunk_size = 512
Settings.chunk_overlap = 50

# 索引存储目录
INDEX_PERSIST_DIR = "./storage"


def build_index(docs_dir: str = "./docs", force_rebuild: bool = False):
    """构建或加载知识库索引"""

    # 尝试从缓存加载
    if not force_rebuild and Path(INDEX_PERSIST_DIR).exists():
        print("📂 从缓存加载索引...")
        storage_context = StorageContext.from_defaults(persist_dir=INDEX_PERSIST_DIR)
        index = load_index_from_storage(storage_context)
        print("✅ 索引加载完成")
        return index

    print(f"📚 从 {docs_dir} 加载文档...")

    if not Path(docs_dir).exists():
        print(f"⚠️  文档目录不存在: {docs_dir}")
        print("请将文档放入 docs/ 目录后重试")
        return None

    documents = SimpleDirectoryReader(
        input_dir=docs_dir,
        recursive=True,
    ).load_data()

    if not documents:
        print("⚠️  未找到任何文档")
        return None

    print(f"✅ 已加载 {len(documents)} 个文档")
    print("🔨 构建向量索引...")

    index = VectorStoreIndex.from_documents(
        documents,
        show_progress=True,
    )

    # 持久化索引
    index.storage_context.persist(persist_dir=INDEX_PERSIST_DIR)
    print(f"💾 索引已保存到: {INDEX_PERSIST_DIR}")

    print("✅ 索引构建完成")
    return index


def query(index, question: str, top_k: int = 3):
    """查询知识库"""
    query_engine = index.as_query_engine(
        similarity_top_k=top_k,
        response_mode="compact",
    )

    print(f"\n❓ 问题: {question}")
    print("🔍 检索中...")

    response = query_engine.query(question)

    print(f"\n💡 回答:\n{response.response}")
    print(f"\n📖 引用来源:")
    for i, node in enumerate(response.source_nodes, 1):
        print(f"  [{i}] 相似度: {node.score:.3f}")
        print(f"      来源: {node.node.metadata.get('file_name', 'unknown')}")
        print(f"      片段: {node.node.text[:100]}...")

    return response


def interactive_mode(index):
    """交互式问答模式"""
    print("\n🎯 进入交互式问答模式（输入 'quit' 退出）")
    print("=" * 60)

    while True:
        try:
            question = input("\n❓ 请输入问题: ").strip()
            if question.lower() in ("quit", "exit", "q"):
                print("👋 退出问答模式")
                break
            if not question:
                continue
            query(index, question)
        except KeyboardInterrupt:
            print("\n👋 退出问答模式")
            break


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description="LlamaIndex本地RAG")
    parser.add_argument("--docs", default="./docs", help="文档目录路径")
    parser.add_argument("--rebuild", action="store_true", help="强制重建索引")
    parser.add_argument("--query", type=str, help="单次查询")
    parser.add_argument("--interactive", action="store_true", help="交互模式")
    args = parser.parse_args()

    # 构建索引
    index = build_index(args.docs, force_rebuild=args.rebuild)

    if index is None:
        print("❌ 无法构建索引，请检查文档目录")
        exit(1)

    if args.query:
        # 单次查询
        query(index, args.query)
    elif args.interactive:
        # 交互模式
        interactive_mode(index)
    else:
        # 默认测试查询
        questions = [
            "如何配置llama.cpp的GPU层数？",
            "LiteLLM Router的路由规则是什么？",
            "性能优化有哪些建议？",
        ]

        for q in questions:
            query(index, q)
            print("\n" + "=" * 60 + "\n")
