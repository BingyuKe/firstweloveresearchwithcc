from fastapi import APIRouter, HTTPException, Depends
from fastapi.responses import StreamingResponse
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select
from pydantic import BaseModel
from database import get_db
from models.user import User, ChatSession, ChatMessage, UserUpload
from routers.auth import get_current_user
from config import settings
import openai
import anthropic
import json

router = APIRouter(prefix="/ai", tags=["ai"])

# 支持的国产模型列表
SUPPORTED_MODELS = {
    "deepseek-chat": {
        "name": "DeepSeek 聊天版",
        "provider": "deepseek",
        "base_url": "https://api.deepseek.com/v1",
        "api_key_env": "DEEPSEEK_API_KEY",
        "description": "综合能力强，适合科研问答",
    },
    "deepseek-reasoner": {
        "name": "DeepSeek 思考版",
        "provider": "deepseek",
        "base_url": "https://api.deepseek.com/v1",
        "api_key_env": "DEEPSEEK_API_KEY",
        "description": "强推理，适合复杂学术分析",
    },
    "qwen-plus": {
        "name": "通义千问 Plus",
        "provider": "qwen",
        "base_url": "https://dashscope.aliyuncs.com/compatible-mode/v1",
        "api_key_env": "QWEN_API_KEY",
        "description": "阿里云，中文理解优秀",
    },
    "qwen-long": {
        "name": "通义千问 Long",
        "provider": "qwen",
        "base_url": "https://dashscope.aliyuncs.com/compatible-mode/v1",
        "api_key_env": "QWEN_API_KEY",
        "description": "超长上下文，适合读长文献",
    },
"MiniMax-M2.7": {
        "name": "海螺AI M2.7",
        "provider": "minimax",
        "sdk": "anthropic",
        "base_url": "https://api.minimaxi.com/anthropic",
        "api_key_env": "MINIMAX_API_KEY",
        "description": "海螺AI，综合能力强",
    },
}


# ─── Schemas ───────────────────────────────────────────────────────────────────

class ChatRequest(BaseModel):
    session_id: int | None = None
    message: str
    model: str = "deepseek-chat"
    # 可选：绑定论文，让 AI 围绕该论文回答
    paper_id: str | None = None


class NewSessionRequest(BaseModel):
    title: str = "新对话"
    model: str = "deepseek-chat"
    paper_id: str | None = None


# ─── Helpers ───────────────────────────────────────────────────────────────────


async def _build_system_prompt(
    user: User, paper_context: str | None, db: AsyncSession,
    user_query: str | None = None,
) -> str:
    """构建系统提示词，融入用户背景 + RAG 检索结果"""
    fields = "、".join(user.research_fields or []) or "科研"
    institution = user.institution or "学术机构"

    # RAG 检索：根据用户提问从向量数据库获取相关内容
    rag_context = ""
    if user_query:
        try:
            from services.rag_service import search
            hits = search(user_id=user.id, query=user_query, top_k=5)
            if hits:
                fragments = []
                for h in hits:
                    fragments.append(f"[来源：{h['filename']}]\n{h['content']}")
                rag_context = "\n\n从用户上传资料中检索到的相关内容：\n" + "\n\n---\n".join(fragments)
        except Exception:
            pass

    # 如果 RAG 没有结果，回退到摘要方式
    if not rag_context:
        result = await db.execute(
            select(UserUpload)
            .where(UserUpload.user_id == user.id)
            .order_by(UserUpload.created_at.desc())
            .limit(5)
        )
        uploads = result.scalars().all()
        if uploads:
            summaries = [f"- {u.original_name}: {u.summary or '（无摘要）'}" for u in uploads]
            rag_context = "\n用户上传的学习资料：\n" + "\n".join(summaries)

    paper_section = ""
    if paper_context:
        paper_section = f"\n\n当前正在讨论的论文摘要：\n{paper_context}"

    return f"""你是「我爱科研」App 的 AI 科研助手。

用户信息：
- 研究领域：{fields}
- 所属机构：{institution}
{rag_context}{paper_section}

你的职责：
1. 解答科研相关问题，包括论文理解、实验设计、统计分析、数据可视化
2. 帮助跨学科合作：比如帮医学生理解统计方法、帮生物学家写代码做图
3. 解释专业术语，给出中英双语解释
4. 基于用户上传的资料给出个性化建议
5. 如果检索内容中包含相关信息，请优先引用这些内容来回答

请用中文回答，专业术语可附英文原文。"""


# ─── Routes ────────────────────────────────────────────────────────────────────

@router.get("/models")
async def list_models():
    """获取支持的 AI 模型列表"""
    return [
        {"id": k, **{kk: vv for kk, vv in v.items() if kk != "api_key_env"}}
        for k, v in SUPPORTED_MODELS.items()
    ]


@router.post("/sessions")
async def create_session(
    req: NewSessionRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """创建新对话会话"""
    session = ChatSession(
        user_id=current_user.id,
        title=req.title,
        model=req.model,
        paper_id=req.paper_id,
    )
    db.add(session)
    await db.commit()
    await db.refresh(session)
    return {"id": session.id, "title": session.title, "model": session.model}


@router.get("/sessions")
async def list_sessions(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """获取用户所有对话会话"""
    result = await db.execute(
        select(ChatSession)
        .where(ChatSession.user_id == current_user.id)
        .order_by(ChatSession.updated_at.desc())
        .limit(50)
    )
    sessions = result.scalars().all()
    return [{"id": s.id, "title": s.title, "model": s.model, "updated_at": s.updated_at.isoformat()} for s in sessions]


@router.get("/sessions/{session_id}/messages")
async def get_messages(
    session_id: int,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """获取会话历史消息"""
    result = await db.execute(
        select(ChatSession).where(
            ChatSession.id == session_id,
            ChatSession.user_id == current_user.id,
        )
    )
    session = result.scalar_one_or_none()
    if not session:
        raise HTTPException(status_code=404, detail="会话不存在")

    result = await db.execute(
        select(ChatMessage)
        .where(ChatMessage.session_id == session_id)
        .order_by(ChatMessage.created_at)
    )
    messages = result.scalars().all()
    return [{"role": m.role, "content": m.content, "created_at": m.created_at.isoformat()} for m in messages]


@router.post("/chat/stream")
async def chat_stream(
    req: ChatRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """流式 AI 对话（SSE）"""
    # 获取或创建会话
    if req.session_id:
        result = await db.execute(
            select(ChatSession).where(
                ChatSession.id == req.session_id,
                ChatSession.user_id == current_user.id,
            )
        )
        session = result.scalar_one_or_none()
        if not session:
            raise HTTPException(status_code=404, detail="会话不存在")
    else:
        session = ChatSession(
            user_id=current_user.id,
            title=req.message[:30] + ("..." if len(req.message) > 30 else ""),
            model=req.model,
            paper_id=req.paper_id,
        )
        db.add(session)
        await db.commit()
        await db.refresh(session)

    # 获取论文上下文
    paper_context = None
    if session.paper_id or req.paper_id:
        from models.paper import Paper
        pid = session.paper_id or req.paper_id
        r = await db.execute(select(Paper).where(Paper.id == pid))
        paper = r.scalar_one_or_none()
        if paper:
            paper_context = f"{paper.title}\n\n{paper.abstract or ''}"

    # 获取历史消息（最近20条）
    result = await db.execute(
        select(ChatMessage)
        .where(ChatMessage.session_id == session.id)
        .order_by(ChatMessage.created_at.desc())
        .limit(20)
    )
    history = list(reversed(result.scalars().all()))

    # 构建消息列表（RAG：将用户问题传入以检索相关文档块）
    system_prompt = await _build_system_prompt(current_user, paper_context, db, user_query=req.message)
    messages = [{"role": "system", "content": system_prompt}]
    for m in history:
        messages.append({"role": m.role, "content": m.content})
    messages.append({"role": "user", "content": req.message})

    # 保存用户消息
    user_msg = ChatMessage(session_id=session.id, role="user", content=req.message)
    db.add(user_msg)
    await db.commit()

    # 流式调用 AI
    model_id = req.model or session.model
    model_info = SUPPORTED_MODELS.get(model_id)
    if not model_info:
        raise HTTPException(status_code=400, detail=f"不支持的模型: {model_id}")

    api_key = getattr(settings, model_info["api_key_env"], None) or ""
    if not api_key.strip():
        raise HTTPException(status_code=400, detail=f"未配置 {model_info['api_key_env']}")

    use_anthropic = model_info.get("sdk") == "anthropic"

    async def generate():
        full_response = ""
        yield f"data: {json.dumps({'session_id': session.id, 'type': 'start'})}\n\n"
        try:
            if use_anthropic:
                # Anthropic SDK（MiniMax）
                client = anthropic.AsyncAnthropic(
                    api_key=api_key,
                    base_url=model_info["base_url"],
                )
                # Anthropic 格式：system 单独传，messages 里不含 system
                user_messages = [m for m in messages if m["role"] != "system"]
                sys_prompt = next((m["content"] for m in messages if m["role"] == "system"), "")

                async with client.messages.stream(
                    model=model_id,
                    max_tokens=4096,
                    system=sys_prompt,
                    messages=user_messages,
                ) as stream:
                    async for event in stream:
                        if event.type == "content_block_delta":
                            if event.delta.type == "thinking_delta":
                                text = event.delta.thinking
                                if text:
                                    full_response += text
                                    yield f"data: {json.dumps({'type': 'reasoning', 'content': text})}\n\n"
                            elif event.delta.type == "text_delta":
                                text = event.delta.text
                                if text:
                                    full_response += text
                                    yield f"data: {json.dumps({'type': 'delta', 'content': text})}\n\n"
            else:
                # OpenAI SDK（DeepSeek / Qwen / Kimi）
                client = openai.AsyncOpenAI(api_key=api_key, base_url=model_info["base_url"])
                stream = await client.chat.completions.create(
                    model=model_id,
                    messages=messages,
                    stream=True,
                    max_tokens=4096,
                )
                async for chunk in stream:
                    delta = chunk.choices[0].delta
                    reasoning = getattr(delta, 'reasoning_content', None) or ""
                    content = delta.content or ""
                    if reasoning:
                        full_response += reasoning
                        yield f"data: {json.dumps({'type': 'reasoning', 'content': reasoning})}\n\n"
                    if content:
                        full_response += content
                        yield f"data: {json.dumps({'type': 'delta', 'content': content})}\n\n"

            # 保存 AI 回复
            ai_msg = ChatMessage(session_id=session.id, role="assistant", content=full_response)
            db.add(ai_msg)
            await db.commit()
            yield f"data: {json.dumps({'type': 'done'})}\n\n"
        except Exception as e:
            yield f"data: {json.dumps({'type': 'error', 'message': str(e)})}\n\n"

    return StreamingResponse(generate(), media_type="text/event-stream")


@router.delete("/sessions/{session_id}")
async def delete_session(
    session_id: int,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(ChatSession).where(
            ChatSession.id == session_id,
            ChatSession.user_id == current_user.id,
        )
    )
    session = result.scalar_one_or_none()
    if not session:
        raise HTTPException(status_code=404, detail="会话不存在")
    await db.delete(session)
    await db.commit()
    return {"ok": True}
