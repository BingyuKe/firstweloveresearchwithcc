from fastapi import APIRouter, HTTPException, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, func, delete
from pydantic import BaseModel
from database import get_db
from models.user import User, CommunityPost, PostComment, PostLike
from routers.auth import get_current_user, maybe_current_user
from routers.notifications import create_notification

router = APIRouter(prefix="/community", tags=["community"])


# ─── Schemas ───────────────────────────────────────────────────────────────────

class PostCreate(BaseModel):
    title: str
    content: str
    post_type: str = "question"  # question | share | collab
    tags: list[str] = []
    paper_id: str | None = None


class CommentCreate(BaseModel):
    content: str
    parent_id: int | None = None  # 二级回复时传父评论 id


# ─── Helpers ───────────────────────────────────────────────────────────────────

def _post_to_dict(post: CommunityPost, is_liked: bool = False) -> dict:
    return {
        "id": post.id,
        "title": post.title,
        "content": post.content,
        "post_type": post.post_type,
        "tags": post.tags or [],
        "paper_id": post.paper_id,
        "likes": post.likes,
        "is_liked": is_liked,
        "created_at": post.created_at.isoformat(),
        "user": {
            "id": post.user.id,
            "username": post.user.username,
            "avatar_url": post.user.avatar_url,
            "research_fields": post.user.research_fields or [],
        } if post.user else None,
    }


def _comment_to_dict(c: PostComment, user: User | None) -> dict:
    return {
        "id": c.id,
        "content": c.content,
        "parent_id": c.parent_id,
        "created_at": c.created_at.isoformat(),
        "user": {
            "id": user.id,
            "username": user.username,
            "avatar_url": user.avatar_url,
        } if user else None,
    }


async def _liked_post_ids(db: AsyncSession, user_id: int, post_ids: list[int]) -> set[int]:
    if not post_ids:
        return set()
    result = await db.execute(
        select(PostLike.post_id).where(
            PostLike.user_id == user_id,
            PostLike.post_id.in_(post_ids),
        )
    )
    return set(result.scalars().all())


# ─── Routes ────────────────────────────────────────────────────────────────────

@router.get("/posts")
async def list_posts(
    tag: str | None = Query(None, description="按学科标签筛选"),
    post_type: str | None = Query(None, description="question | share | collab"),
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=50),
    current_user: User | None = Depends(maybe_current_user),
    db: AsyncSession = Depends(get_db),
):
    """获取社区帖子列表"""
    query = select(CommunityPost).order_by(CommunityPost.created_at.desc())

    if post_type:
        query = query.where(CommunityPost.post_type == post_type)

    # SQLite 不支持 JSON 查询，用 Python 过滤
    result = await db.execute(query.offset((page - 1) * page_size).limit(page_size * 3))
    posts = result.scalars().all()

    if tag:
        posts = [p for p in posts if tag in (p.tags or [])]

    posts = posts[:page_size]

    liked_ids = (
        await _liked_post_ids(db, current_user.id, [p.id for p in posts])
        if current_user else set()
    )

    output = []
    for post in posts:
        result = await db.execute(select(User).where(User.id == post.user_id))
        post.user = result.scalar_one_or_none()
        output.append(_post_to_dict(post, is_liked=post.id in liked_ids))

    return output


@router.post("/posts")
async def create_post(
    req: PostCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """发布帖子"""
    post = CommunityPost(
        user_id=current_user.id,
        title=req.title,
        content=req.content,
        post_type=req.post_type,
        tags=req.tags,
        paper_id=req.paper_id,
    )
    db.add(post)
    await db.commit()
    await db.refresh(post)
    post.user = current_user
    return _post_to_dict(post)


@router.get("/posts/{post_id}")
async def get_post(
    post_id: int,
    current_user: User | None = Depends(maybe_current_user),
    db: AsyncSession = Depends(get_db),
):
    """获取帖子详情（含扁平化评论列表，前端根据 parent_id 渲染成树）"""
    result = await db.execute(select(CommunityPost).where(CommunityPost.id == post_id))
    post = result.scalar_one_or_none()
    if not post:
        raise HTTPException(status_code=404, detail="帖子不存在")

    result = await db.execute(select(User).where(User.id == post.user_id))
    post.user = result.scalar_one_or_none()

    result = await db.execute(
        select(PostComment)
        .where(PostComment.post_id == post_id)
        .order_by(PostComment.created_at)
    )
    comments = result.scalars().all()

    # 批量加载评论作者
    user_ids = list({c.user_id for c in comments})
    users_map: dict[int, User] = {}
    if user_ids:
        result = await db.execute(select(User).where(User.id.in_(user_ids)))
        users_map = {u.id: u for u in result.scalars().all()}

    is_liked = False
    if current_user:
        result = await db.execute(
            select(PostLike).where(
                PostLike.post_id == post_id,
                PostLike.user_id == current_user.id,
            )
        )
        is_liked = result.scalar_one_or_none() is not None

    data = _post_to_dict(post, is_liked=is_liked)
    data["comments"] = [_comment_to_dict(c, users_map.get(c.user_id)) for c in comments]
    return data


@router.post("/posts/{post_id}/comments")
async def add_comment(
    post_id: int,
    req: CommentCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(select(CommunityPost).where(CommunityPost.id == post_id))
    post = result.scalar_one_or_none()
    if not post:
        raise HTTPException(status_code=404, detail="帖子不存在")

    # 父评论校验 / validate parent comment
    parent: PostComment | None = None
    if req.parent_id:
        result = await db.execute(select(PostComment).where(PostComment.id == req.parent_id))
        parent = result.scalar_one_or_none()
        if not parent or parent.post_id != post_id:
            raise HTTPException(status_code=400, detail="父评论不存在或不属于该帖子")

    comment = PostComment(
        post_id=post_id,
        user_id=current_user.id,
        content=req.content,
        parent_id=req.parent_id,
    )
    db.add(comment)
    await db.flush()

    # 触发通知：楼主收到 comment，父评论作者收到 reply
    if parent is None:
        await create_notification(
            db,
            user_id=post.user_id,
            actor_id=current_user.id,
            type="comment",
            post_id=post_id,
            comment_id=comment.id,
            preview=req.content,
        )
    else:
        await create_notification(
            db,
            user_id=parent.user_id,
            actor_id=current_user.id,
            type="reply",
            post_id=post_id,
            comment_id=comment.id,
            preview=req.content,
        )

    await db.commit()
    await db.refresh(comment)
    return _comment_to_dict(comment, current_user)


@router.post("/posts/{post_id}/like")
async def like_post(
    post_id: int,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """点赞 / 取消点赞（toggle）"""
    result = await db.execute(select(CommunityPost).where(CommunityPost.id == post_id))
    post = result.scalar_one_or_none()
    if not post:
        raise HTTPException(status_code=404, detail="帖子不存在")

    result = await db.execute(
        select(PostLike).where(
            PostLike.post_id == post_id,
            PostLike.user_id == current_user.id,
        )
    )
    existing = result.scalar_one_or_none()

    if existing:
        await db.execute(delete(PostLike).where(PostLike.id == existing.id))
        post.likes = max(0, post.likes - 1)
        await db.commit()
        return {"liked": False, "likes": post.likes}

    db.add(PostLike(post_id=post_id, user_id=current_user.id))
    post.likes = post.likes + 1

    await create_notification(
        db,
        user_id=post.user_id,
        actor_id=current_user.id,
        type="like",
        post_id=post_id,
        preview=post.title,
    )
    await db.commit()
    return {"liked": True, "likes": post.likes}


@router.get("/tags")
async def list_popular_tags():
    """返回学科标签列表"""
    return [
        {"name": "医学", "icon": "🏥"},
        {"name": "生物", "icon": "🧬"},
        {"name": "化学", "icon": "⚗️"},
        {"name": "物理", "icon": "⚛️"},
        {"name": "统计", "icon": "📊"},
        {"name": "编程", "icon": "💻"},
        {"name": "机器学习", "icon": "🤖"},
        {"name": "神经科学", "icon": "🧠"},
        {"name": "生态", "icon": "🌿"},
        {"name": "材料", "icon": "🔬"},
        {"name": "数学", "icon": "📐"},
        {"name": "经济", "icon": "📈"},
    ]
