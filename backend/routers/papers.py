from fastapi import APIRouter, HTTPException, Query, Depends
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select
from database import get_db
from models.paper import Paper
from services import arxiv_service, pubmed_service
from services.translator import translate_text, translate_paragraphs
from datetime import datetime
import re

router = APIRouter(prefix="/papers", tags=["papers"])


@router.get("/search")
async def search_papers(
    q: str = Query(..., description="搜索关键词"),
    source: str = Query("arxiv", description="数据源: arxiv | pubmed"),
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=50),
    db: AsyncSession = Depends(get_db),
):
    start = (page - 1) * page_size

    if source == "arxiv":
        papers = await arxiv_service.search_papers(
            query=f"all:{q}", max_results=page_size, start=start
        )
    elif source == "pubmed":
        papers = await pubmed_service.search_papers(
            query=q, max_results=page_size, start=start
        )
    else:
        raise HTTPException(status_code=400, detail="Unknown source")

    # 缓存到数据库（只存基本信息）
    for p in papers:
        await _upsert_paper(p, db)

    return papers


@router.get("/{paper_id}")
async def get_paper(paper_id: str, db: AsyncSession = Depends(get_db)):
    """获取论文详情，如数据库已有则直接返回"""
    result = await db.execute(select(Paper).where(Paper.id == paper_id))
    paper = result.scalar_one_or_none()

    if paper:
        return _paper_to_dict(paper)

    raise HTTPException(status_code=404, detail="Paper not found")


@router.get("/{paper_id}/bilingual")
async def get_bilingual_paper(paper_id: str, db: AsyncSession = Depends(get_db)):
    """
    获取双语版本论文。
    先查缓存，无则翻译摘要段落并缓存。
    """
    result = await db.execute(select(Paper).where(Paper.id == paper_id))
    paper = result.scalar_one_or_none()

    if not paper:
        raise HTTPException(status_code=404, detail="Paper not found")

    # arXiv 论文：如果缓存段落很少（说明只缓存了摘要），强制重新抓全文
    is_arxiv = paper.source == "arxiv" and paper.id.startswith("arxiv:")
    cached_paragraphs = paper.paragraphs or []
    if paper.paragraphs and not (is_arxiv and len(cached_paragraphs) <= 5):
        return {
            "id": paper.id,
            "title": paper.title,
            "title_zh": paper.title_zh,
            "paragraphs": paper.paragraphs,
        }

    # arXiv 论文尝试抓 HTML 全文
    paragraphs_en = []
    if paper.source == "arxiv" and paper.id.startswith("arxiv:"):
        arxiv_id = paper.id.removeprefix("arxiv:")
        paragraphs_en = await arxiv_service.fetch_full_text(arxiv_id)

    # 全文抓不到则用摘要
    if not paragraphs_en:
        paragraphs_en = _split_into_paragraphs(paper.abstract or "")
    if not paragraphs_en:
        return {
            "id": paper.id,
            "title": paper.title,
            "title_zh": paper.title_zh or await translate_text(paper.title, db),
            "paragraphs": [],
        }

    # 翻译所有段落
    paragraphs_zh = await translate_paragraphs(paragraphs_en, db)
    title_zh = paper.title_zh or await translate_text(paper.title, db)

    paragraphs = [
        {"en": en, "zh": zh}
        for en, zh in zip(paragraphs_en, paragraphs_zh)
    ]

    # 更新缓存
    paper.title_zh = title_zh
    paper.paragraphs = paragraphs
    await db.commit()

    return {
        "id": paper.id,
        "title": paper.title,
        "title_zh": title_zh,
        "paragraphs": paragraphs,
    }


def _split_into_paragraphs(text: str) -> list[str]:
    """将文本拆分为段落"""
    if not text:
        return []
    # 先按换行符拆
    paragraphs = [p.strip() for p in text.split("\n\n") if p.strip()]
    if len(paragraphs) <= 1:
        # 按句子拆（每3句一段）
        import re
        sentences = re.split(r"(?<=[.!?])\s+", text.strip())
        paragraphs = []
        for i in range(0, len(sentences), 3):
            chunk = " ".join(sentences[i:i+3]).strip()
            if chunk:
                paragraphs.append(chunk)
    return paragraphs


async def _upsert_paper(p: dict, db: AsyncSession):
    result = await db.execute(select(Paper).where(Paper.id == p["id"]))
    existing = result.scalar_one_or_none()
    if not existing:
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
            source=p.get("source", "unknown"),
            categories=p.get("categories", []),
        )
        db.add(paper)
        try:
            await db.commit()
        except Exception:
            await db.rollback()


def _paper_to_dict(paper: Paper) -> dict:
    return {
        "id": paper.id,
        "title": paper.title,
        "title_zh": paper.title_zh,
        "abstract": paper.abstract,
        "abstract_zh": paper.abstract_zh,
        "authors": paper.authors,
        "journal": paper.journal,
        "doi": paper.doi,
        "url": paper.url,
        "pdf_url": paper.pdf_url,
        "published_at": paper.published_at.isoformat() if paper.published_at else None,
        "source": paper.source,
        "categories": paper.categories,
        "paragraphs": paper.paragraphs,
    }
