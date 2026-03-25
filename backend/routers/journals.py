from fastapi import APIRouter, HTTPException, Depends
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select
from database import get_db
from models.paper import Paper
from services.rss_service import get_all_journals, get_journal, fetch_journal_papers

router = APIRouter(prefix="/journals", tags=["journals"])


@router.get("")
async def list_journals():
    """获取所有支持的期刊列表"""
    return get_all_journals()


@router.get("/{journal_id}")
async def get_journal_info(journal_id: str):
    journal = get_journal(journal_id)
    if not journal:
        raise HTTPException(status_code=404, detail="Journal not found")
    return journal


@router.get("/{journal_id}/papers")
async def get_journal_papers(
    journal_id: str, max_results: int = 20, db: AsyncSession = Depends(get_db)
):
    """获取指定期刊的最新论文（来自 RSS），并缓存到数据库"""
    papers = await fetch_journal_papers(journal_id, max_results)

    # 存入数据库，供双语阅读接口使用
    for p in papers:
        result = await db.execute(select(Paper).where(Paper.id == p["id"]))
        if not result.scalar_one_or_none():
            paper = Paper(
                id=p["id"],
                title=p.get("title", ""),
                abstract=p.get("abstract"),
                authors=p.get("authors", []),
                journal=p.get("journal"),
                doi=p.get("doi"),
                url=p.get("url"),
                pdf_url=p.get("pdf_url"),
                published_at=p.get("published_at"),
                source=p.get("source", "rss"),
                categories=p.get("categories", []),
            )
            db.add(paper)
    try:
        await db.commit()
    except Exception:
        await db.rollback()

    return papers
