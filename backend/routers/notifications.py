"""通知 / Notifications

统一的站内消息入口：点赞、评论、回复、关注、私信。
外部路由通过 `create_notification()` helper 生成通知。
"""
from fastapi import APIRouter, Depends, Query, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, func, update
from database import get_db
from models.user import User, Notification, CommunityPost, PostComment
from routers.auth import get_current_user

router = APIRouter(prefix="/notifications", tags=["notifications"])


# ─── Helper（供其他 router 调用） ───────────────────────────────────────────────

async def create_notification(
    db: AsyncSession,
    *,
    user_id: int,
    actor_id: int | None,
    type: str,
    post_id: int | None = None,
    comment_id: int | None = None,
    preview: str | None = None,
) -> None:
    """创建一条通知。self-触发（actor == user）静默跳过，不污染收件箱。"""
    if actor_id is not None and actor_id == user_id:
        return
    notif = Notification(
        user_id=user_id,
        actor_id=actor_id,
        type=type,
        post_id=post_id,
        comment_id=comment_id,
        preview=(preview[:200] if preview else None),
    )
    db.add(notif)
    # 注意：调用方负责 commit（通常已经 commit 了主业务数据）
    await db.flush()


# ─── Routes ────────────────────────────────────────────────────────────────────

@router.get("")
async def list_notifications(
    unread_only: bool = Query(False),
    page: int = Query(1, ge=1),
    page_size: int = Query(30, ge=1, le=100),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """拉取通知列表，带 actor/post/comment 概要"""
    q = select(Notification).where(Notification.user_id == current_user.id)
    if unread_only:
        q = q.where(Notification.is_read == False)  # noqa: E712
    q = q.order_by(Notification.created_at.desc()).offset((page - 1) * page_size).limit(page_size)

    result = await db.execute(q)
    notifs = result.scalars().all()

    output = []
    for n in notifs:
        actor = None
        if n.actor_id:
            result = await db.execute(select(User).where(User.id == n.actor_id))
            u = result.scalar_one_or_none()
            if u:
                actor = {"id": u.id, "username": u.username, "avatar_url": u.avatar_url}

        post_title = None
        if n.post_id:
            result = await db.execute(select(CommunityPost.title).where(CommunityPost.id == n.post_id))
            post_title = result.scalar_one_or_none()

        output.append({
            "id": n.id,
            "type": n.type,
            "actor": actor,
            "post_id": n.post_id,
            "post_title": post_title,
            "comment_id": n.comment_id,
            "preview": n.preview,
            "is_read": n.is_read,
            "created_at": n.created_at.isoformat(),
        })

    return output


@router.get("/unread_count")
async def unread_count(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(func.count(Notification.id)).where(
            Notification.user_id == current_user.id,
            Notification.is_read == False,  # noqa: E712
        )
    )
    return {"unread": result.scalar() or 0}


@router.post("/read_all")
async def mark_all_read(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    await db.execute(
        update(Notification)
        .where(Notification.user_id == current_user.id, Notification.is_read == False)  # noqa: E712
        .values(is_read=True)
    )
    await db.commit()
    return {"ok": True}


@router.post("/{notif_id}/read")
async def mark_read(
    notif_id: int,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(select(Notification).where(Notification.id == notif_id))
    n = result.scalar_one_or_none()
    if not n or n.user_id != current_user.id:
        raise HTTPException(status_code=404, detail="通知不存在")
    n.is_read = True
    await db.commit()
    return {"ok": True}
