from fastapi import APIRouter, HTTPException, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, func
from pydantic import BaseModel
from database import get_db
from models.user import User, CommunityPost, PostComment
from routers.auth import get_current_user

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


# ─── Helpers ───────────────────────────────────────────────────────────────────

def _post_to_dict(post: CommunityPost, user: User | None = None) -> dict:
    return {
        "id": post.id,
        "title": post.title,
        "content": post.content,
        "post_type": post.post_type,
        "tags": post.tags or [],
        "paper_id": post.paper_id,
        "likes": post.likes,
        "created_at": post.created_at.isoformat(),
        "user": {
            "id": post.user.id,
            "username": post.user.username,
            "avatar_url": post.user.avatar_url,
            "research_fields": post.user.research_fields or [],
        } if post.user else None,
    }


# ─── Routes ────────────────────────────────────────────────────────────────────

@router.get("/posts")
async def list_posts(
    tag: str | None = Query(None, description="按学科标签筛选"),
    post_type: str | None = Query(None, description="question | share | collab"),
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=50),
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

    # 加载用户信息
    output = []
    for post in posts:
        result = await db.execute(select(User).where(User.id == post.user_id))
        post.user = result.scalar_one_or_none()
        output.append(_post_to_dict(post))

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
async def get_post(post_id: int, db: AsyncSession = Depends(get_db)):
    """获取帖子详情（含评论）"""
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

    comments_out = []
    for c in comments:
        result = await db.execute(select(User).where(User.id == c.user_id))
        c_user = result.scalar_one_or_none()
        comments_out.append({
            "id": c.id,
            "content": c.content,
            "created_at": c.created_at.isoformat(),
            "user": {
                "id": c_user.id,
                "username": c_user.username,
                "avatar_url": c_user.avatar_url,
            } if c_user else None,
        })

    data = _post_to_dict(post)
    data["comments"] = comments_out
    return data


@router.post("/posts/{post_id}/comments")
async def add_comment(
    post_id: int,
    req: CommentCreate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(select(CommunityPost).where(CommunityPost.id == post_id))
    if not result.scalar_one_or_none():
        raise HTTPException(status_code=404, detail="帖子不存在")

    comment = PostComment(
        post_id=post_id,
        user_id=current_user.id,
        content=req.content,
    )
    db.add(comment)
    await db.commit()
    await db.refresh(comment)
    return {
        "id": comment.id,
        "content": comment.content,
        "created_at": comment.created_at.isoformat(),
        "user": {
            "id": current_user.id,
            "username": current_user.username,
            "avatar_url": current_user.avatar_url,
        },
    }


@router.post("/posts/{post_id}/like")
async def like_post(
    post_id: int,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(select(CommunityPost).where(CommunityPost.id == post_id))
    post = result.scalar_one_or_none()
    if not post:
        raise HTTPException(status_code=404, detail="帖子不存在")
    post.likes += 1
    await db.commit()
    return {"likes": post.likes}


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
