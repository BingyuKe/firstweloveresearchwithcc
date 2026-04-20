from fastapi import APIRouter, HTTPException, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, or_, and_, func, case
from pydantic import BaseModel
from database import get_db
from models.user import User, PrivateMessage
from routers.auth import get_current_user
from routers.notifications import create_notification

router = APIRouter(prefix="/messages", tags=["messages"])


class SendMessage(BaseModel):
    receiver_id: int
    content: str


# ─── Routes ────────────────────────────────────────────────────────────────────

@router.post("/send")
async def send_message(
    req: SendMessage,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """发送私信"""
    if req.receiver_id == current_user.id:
        raise HTTPException(status_code=400, detail="不能给自己发私信")

    result = await db.execute(select(User).where(User.id == req.receiver_id))
    if not result.scalar_one_or_none():
        raise HTTPException(status_code=404, detail="用户不存在")

    msg = PrivateMessage(
        sender_id=current_user.id,
        receiver_id=req.receiver_id,
        content=req.content,
    )
    db.add(msg)
    await db.flush()

    await create_notification(
        db,
        user_id=req.receiver_id,
        actor_id=current_user.id,
        type="message",
        preview=req.content,
    )

    await db.commit()
    await db.refresh(msg)
    return {"id": msg.id, "content": msg.content, "created_at": msg.created_at.isoformat()}


@router.get("/conversations")
async def list_conversations(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """获取对话列表（按对方用户分组，返回最新一条）"""
    # 查询所有与我相关的消息
    result = await db.execute(
        select(PrivateMessage)
        .where(
            or_(
                PrivateMessage.sender_id == current_user.id,
                PrivateMessage.receiver_id == current_user.id,
            )
        )
        .order_by(PrivateMessage.created_at.desc())
    )
    messages = result.scalars().all()

    # 按对方用户分组
    conversations = {}
    for m in messages:
        other_id = m.receiver_id if m.sender_id == current_user.id else m.sender_id
        if other_id not in conversations:
            conversations[other_id] = {
                "last_message": m.content,
                "last_time": m.created_at.isoformat(),
                "unread": 0,
            }
        if m.receiver_id == current_user.id and not m.is_read:
            conversations[other_id]["unread"] += 1

    # 加载对方用户信息
    output = []
    for other_id, conv in conversations.items():
        result = await db.execute(select(User).where(User.id == other_id))
        user = result.scalar_one_or_none()
        if user:
            output.append({
                "user": {
                    "id": user.id,
                    "username": user.username,
                    "avatar_url": user.avatar_url,
                    "institution": user.institution,
                },
                **conv,
            })

    return output


@router.get("/with/{user_id}")
async def get_messages_with_user(
    user_id: int,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    page: int = Query(1, ge=1),
):
    """获取与某用户的对话消息"""
    result = await db.execute(
        select(PrivateMessage)
        .where(
            or_(
                and_(PrivateMessage.sender_id == current_user.id, PrivateMessage.receiver_id == user_id),
                and_(PrivateMessage.sender_id == user_id, PrivateMessage.receiver_id == current_user.id),
            )
        )
        .order_by(PrivateMessage.created_at.desc())
        .offset((page - 1) * 50)
        .limit(50)
    )
    messages = list(reversed(result.scalars().all()))

    # 标记为已读
    for m in messages:
        if m.receiver_id == current_user.id and not m.is_read:
            m.is_read = True
    await db.commit()

    return [
        {
            "id": m.id,
            "sender_id": m.sender_id,
            "receiver_id": m.receiver_id,
            "content": m.content,
            "is_read": m.is_read,
            "is_mine": m.sender_id == current_user.id,
            "created_at": m.created_at.isoformat(),
        }
        for m in messages
    ]


@router.get("/unread_count")
async def unread_count(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """未读消息数"""
    result = await db.execute(
        select(func.count(PrivateMessage.id))
        .where(
            PrivateMessage.receiver_id == current_user.id,
            PrivateMessage.is_read == False,
        )
    )
    count = result.scalar() or 0
    return {"unread": count}
