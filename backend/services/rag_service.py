"""
RAG 服务：文档切块 → 向量化 → 存入 ChromaDB → 语义检索
使用通义千问 text-embedding-v3 生成向量
"""

import chromadb
from chromadb.config import Settings as ChromaSettings
import openai
import os
import re
from config import settings

# ChromaDB 持久化存储
_chroma_client = chromadb.PersistentClient(
    path=os.path.join(os.path.dirname(os.path.dirname(__file__)), "chroma_data"),
    settings=ChromaSettings(anonymized_telemetry=False),
)

# 通义千问 Embedding API（OpenAI 兼容）
_embed_client = openai.OpenAI(
    api_key=settings.QWEN_API_KEY,
    base_url="https://dashscope.aliyuncs.com/compatible-mode/v1",
)

EMBEDDING_MODEL = "text-embedding-v3"
CHUNK_SIZE = 500  # 每个块约 500 字
CHUNK_OVERLAP = 50  # 块之间重叠 50 字
TOP_K = 5  # 检索返回前 5 个最相关的块


def _get_collection(user_id: int) -> chromadb.Collection:
    """每个用户一个 collection"""
    return _chroma_client.get_or_create_collection(
        name=f"user_{user_id}",
        metadata={"hnsw:space": "cosine"},
    )


def _chunk_text(text: str) -> list[str]:
    """将长文本切成重叠的块"""
    if not text or not text.strip():
        return []

    # 先按段落分割
    paragraphs = re.split(r'\n{2,}', text.strip())

    chunks = []
    current_chunk = ""

    for para in paragraphs:
        para = para.strip()
        if not para:
            continue

        # 如果当前段落本身就很长，按句子切分
        if len(para) > CHUNK_SIZE:
            sentences = re.split(r'(?<=[。！？.!?\n])', para)
            for sent in sentences:
                sent = sent.strip()
                if not sent:
                    continue
                if len(current_chunk) + len(sent) > CHUNK_SIZE:
                    if current_chunk:
                        chunks.append(current_chunk.strip())
                        # 保留重叠部分
                        current_chunk = current_chunk[-CHUNK_OVERLAP:] + sent
                    else:
                        current_chunk = sent
                else:
                    current_chunk += sent
        else:
            if len(current_chunk) + len(para) > CHUNK_SIZE:
                if current_chunk:
                    chunks.append(current_chunk.strip())
                    current_chunk = current_chunk[-CHUNK_OVERLAP:] + "\n" + para
                else:
                    current_chunk = para
            else:
                current_chunk += ("\n" if current_chunk else "") + para

    if current_chunk.strip():
        chunks.append(current_chunk.strip())

    return [c for c in chunks if len(c) > 20]  # 过滤太短的块


def _get_embeddings(texts: list[str]) -> list[list[float]]:
    """调用通义千问 API 获取向量，支持批量"""
    if not texts:
        return []

    # API 每次最多 25 条
    all_embeddings = []
    for i in range(0, len(texts), 25):
        batch = texts[i:i + 25]
        response = _embed_client.embeddings.create(
            model=EMBEDDING_MODEL,
            input=batch,
        )
        all_embeddings.extend([d.embedding for d in response.data])

    return all_embeddings


def index_document(user_id: int, upload_id: int, filename: str, content: str) -> int:
    """将文档切块并索引到向量数据库，返回块数"""
    chunks = _chunk_text(content)
    if not chunks:
        return 0

    collection = _get_collection(user_id)

    # 先删除该文档的旧索引
    try:
        collection.delete(where={"upload_id": upload_id})
    except Exception:
        pass

    # 获取向量
    embeddings = _get_embeddings(chunks)

    # 写入 ChromaDB
    ids = [f"doc_{upload_id}_chunk_{i}" for i in range(len(chunks))]
    metadatas = [
        {"upload_id": upload_id, "filename": filename, "chunk_index": i}
        for i in range(len(chunks))
    ]

    collection.add(
        ids=ids,
        embeddings=embeddings,
        documents=chunks,
        metadatas=metadatas,
    )

    return len(chunks)


def delete_document(user_id: int, upload_id: int):
    """删除文档的所有向量索引"""
    try:
        collection = _get_collection(user_id)
        collection.delete(where={"upload_id": upload_id})
    except Exception:
        pass


def search(user_id: int, query: str, top_k: int = TOP_K) -> list[dict]:
    """根据用户提问检索最相关的文档块"""
    try:
        collection = _get_collection(user_id)
        if collection.count() == 0:
            return []
    except Exception:
        return []

    # 获取查询向量
    query_embedding = _get_embeddings([query])
    if not query_embedding:
        return []

    results = collection.query(
        query_embeddings=query_embedding,
        n_results=min(top_k, collection.count()),
        include=["documents", "metadatas", "distances"],
    )

    hits = []
    for i in range(len(results["ids"][0])):
        hits.append({
            "content": results["documents"][0][i],
            "filename": results["metadatas"][0][i].get("filename", ""),
            "distance": results["distances"][0][i],
        })

    return hits
