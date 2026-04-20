"""关注 / Follow

follower 关注 followed。对称查询：谁关注了我 / 我关注了谁 / 关注数。
"""
from fastapi import APIRouter, HTTPException, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, func, delete
from database import get_db
from models.user import User, Follow
from routers.auth import get_current_user
from routers.notifications import create_notification

router = APIRouter(prefix="/follows", tags=["follows"])


def _user_brief(user: User) -> dict:
    return {
        "id": user.id,
        "username": user.username,
        "avatar_url": user.avatar_url,
        "institution": user.institution,
        "bio": user.bio,
        "research_fields": user.research_fields or [],
    }


@router.post("/{user_id}")
async def follow_user(
    user_id: int,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """关注某用户"""
    if user_id == current_user.id:
        raise HTTPException(status_code=400, detail="不能关注自己")

    result = await db.execute(select(User).where(User.id == user_id))
    target = result.scalar_one_or_none()
    if not target:
        raise HTTPException(status_code=404, detail="用户不存在")

    # 已关注则幂等返回
    result = await db.execute(
        select(Follow).where(
            Follow.follower_id == current_user.id,
            Follow.followed_id == user_id,
        )
    )
    if result.scalar_one_or_none():
        return {"following": True}

    db.add(Follow(follower_id=current_user.id, followed_id=user_id))
    await create_notification(
        db,
        user_id=user_id,
        actor_id=current_user.id,
        type="follow",
        preview=f"{current_user.username} 关注了你",
    )
    await db.commit()
    return {"following": True}


@router.delete("/{user_id}")
async def unfollow_user(
    user_id: int,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """取消关注"""
    await db.execute(
        delete(Follow).where(
            Follow.follower_id == current_user.id,
            Follow.followed_id == user_id,
        )
    )
    await db.commit()
    return {"following": False}


@router.get("/status/{user_id}")
async def follow_status(
    user_id: int,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """查询我是否关注 user_id + 对方是否回关 + 双方粉丝数"""
    result = await db.execute(
        select(Follow).where(
            Follow.follower_id == current_user.id,
            Follow.followed_id == user_id,
        )
    )
    i_follow = result.scalar_one_or_none() is not None

    result = await db.execute(
        select(Follow).where(
            Follow.follower_id == user_id,
            Follow.followed_id == current_user.id,
        )
    )
    follows_me = result.scalar_one_or_none() is not None

    result = await db.execute(
        select(func.count(Follow.id)).where(Follow.followed_id == user_id)
    )
    followers = result.scalar() or 0

    result = await db.execute(
        select(func.count(Follow.id)).where(Follow.follower_id == user_id)
    )
    following = result.scalar() or 0

    return {
        "following": i_follow,
        "follows_me": follows_me,
        "followers_count": followers,
        "following_count": following,
    }


@router.get("/followers/{user_id}")
async def list_followers(
    user_id: int,
    db: AsyncSession = Depends(get_db),
    limit: int = Query(100, ge=1, le=200),
):
    """user_id 的粉丝列表"""
    result = await db.execute(
        select(User)
        .join(Follow, Follow.follower_id == User.id)
        .where(Follow.followed_id == user_id)
        .order_by(Follow.created_at.desc())
        .limit(limit)
    )
    return [_user_brief(u) for u in result.scalars().all()]


@router.get("/following/{user_id}")
async def list_following(
    user_id: int,
    db: AsyncSession = Depends(get_db),
    limit: int = Query(100, ge=1, le=200),
):
    """user_id 关注了哪些人"""
    result = await db.execute(
        select(User)
        .join(Follow, Follow.followed_id == User.id)
        .where(Follow.follower_id == user_id)
        .order_by(Follow.created_at.desc())
        .limit(limit)
    )
    return [_user_brief(u) for u in result.scalars().all()]
