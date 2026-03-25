from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select
from pydantic import BaseModel
from database import get_db
from models.user import User
from routers.auth import get_current_user

router = APIRouter(prefix="/matching", tags=["matching"])


# ─── Schemas ───────────────────────────────────────────────────────────────────

class ProfileUpdate(BaseModel):
    skills: list[str] | None = None
    goals: str | None = None
    collaboration_needs: list[str] | None = None
    education_level: str | None = None


# ─── Helpers ───────────────────────────────────────────────────────────────────

def _match_score(me: User, other: User) -> int:
    """规则匹配打分：我的需求 ∩ 对方技能 + 对方需求 ∩ 我的技能"""
    score = 0
    my_needs = set(me.collaboration_needs or [])
    my_skills = set(me.skills or [])
    my_fields = set(me.research_fields or [])
    other_needs = set(other.collaboration_needs or [])
    other_skills = set(other.skills or [])
    other_fields = set(other.research_fields or [])

    # 我需要的 ∩ 对方会的 → 高分
    score += len(my_needs & other_skills) * 3
    score += len(my_needs & other_fields) * 2
    # 对方需要的 ∩ 我会的 → 互惠
    score += len(other_needs & my_skills) * 3
    score += len(other_needs & my_fields) * 2
    # 有共同领域也加分（跨学科交叉）
    score += len(my_fields & other_fields)
    return score


def _user_card(user: User) -> dict:
    return {
        "id": user.id,
        "username": user.username,
        "avatar_url": user.avatar_url,
        "bio": user.bio,
        "institution": user.institution,
        "research_fields": user.research_fields or [],
        "skills": user.skills or [],
        "goals": user.goals,
        "collaboration_needs": user.collaboration_needs or [],
        "education_level": user.education_level,
    }


# ─── Routes ────────────────────────────────────────────────────────────────────

@router.put("/profile")
async def update_matching_profile(
    req: ProfileUpdate,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """更新用户的匹配信息（技能、目标、合作需求）"""
    if req.skills is not None:
        current_user.skills = req.skills
    if req.goals is not None:
        current_user.goals = req.goals
    if req.collaboration_needs is not None:
        current_user.collaboration_needs = req.collaboration_needs
    if req.education_level is not None:
        current_user.education_level = req.education_level
    await db.commit()
    await db.refresh(current_user)
    return _user_card(current_user)


@router.get("/profile")
async def get_matching_profile(
    current_user: User = Depends(get_current_user),
):
    """获取当前用户匹配信息"""
    return _user_card(current_user)


@router.get("/recommend")
async def recommend_collaborators(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
    limit: int = Query(20, ge=1, le=50),
):
    """为当前用户推荐合作者"""
    result = await db.execute(
        select(User).where(
            User.id != current_user.id,
            User.is_active == True,
        ).limit(200)
    )
    candidates = result.scalars().all()

    scored = []
    for u in candidates:
        s = _match_score(current_user, u)
        # 至少有技能或需求才推荐
        if s > 0 or (u.skills and len(u.skills) > 0) or (u.collaboration_needs and len(u.collaboration_needs) > 0):
            scored.append((s, u))

    scored.sort(key=lambda x: x[0], reverse=True)

    return [
        {**_user_card(u), "match_score": s}
        for s, u in scored[:limit]
    ]


@router.get("/search")
async def search_users(
    q: str = Query("", description="搜索用户名/机构"),
    field: str | None = Query(None, description="按领域筛选"),
    skill: str | None = Query(None, description="按技能筛选"),
    db: AsyncSession = Depends(get_db),
):
    """搜索用户"""
    query = select(User).where(User.is_active == True)

    if q.strip():
        query = query.where(
            User.username.contains(q) | User.institution.contains(q)
        )

    result = await db.execute(query.limit(100))
    users = result.scalars().all()

    # SQLite JSON 过滤用 Python
    if field:
        users = [u for u in users if field in (u.research_fields or [])]
    if skill:
        users = [u for u in users if skill in (u.skills or [])]

    return [_user_card(u) for u in users[:30]]
