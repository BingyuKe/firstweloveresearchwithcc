from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, delete
from database import get_db
from models.vocab import VocabEntry
from services.word_service import lookup_word
from typing import Optional

router = APIRouter(prefix="/vocab", tags=["vocab"])


class AddVocabRequest(BaseModel):
    device_id: str
    word: str
    context_sentence: Optional[str] = None
    paper_id: Optional[str] = None
    paper_title: Optional[str] = None


@router.post("")
async def add_vocab(req: AddVocabRequest, db: AsyncSession = Depends(get_db)):
    """添加单词到生词本"""
    # 查询是否已存在
    result = await db.execute(
        select(VocabEntry).where(
            VocabEntry.device_id == req.device_id,
            VocabEntry.word == req.word.lower(),
        )
    )
    existing = result.scalar_one_or_none()
    if existing:
        return {"message": "already_exists", "entry": _entry_to_dict(existing)}

    # 查询词义
    word_info = await lookup_word(req.word)

    entry = VocabEntry(
        device_id=req.device_id,
        word=req.word.lower(),
        definition="; ".join(
            d["definition"] for d in word_info.get("definitions", [])[:2]
        ) or None,
        definition_zh=word_info.get("definition_zh"),
        context_sentence=req.context_sentence,
        paper_id=req.paper_id,
        paper_title=req.paper_title,
    )
    db.add(entry)
    await db.commit()
    await db.refresh(entry)

    return {"message": "added", "entry": _entry_to_dict(entry)}


@router.get("")
async def list_vocab(
    device_id: str = Query(...),
    db: AsyncSession = Depends(get_db),
):
    """获取生词本列表"""
    result = await db.execute(
        select(VocabEntry)
        .where(VocabEntry.device_id == device_id)
        .order_by(VocabEntry.created_at.desc())
    )
    entries = result.scalars().all()
    return [_entry_to_dict(e) for e in entries]


@router.delete("/{entry_id}")
async def delete_vocab(
    entry_id: int,
    device_id: str = Query(...),
    db: AsyncSession = Depends(get_db),
):
    """删除生词"""
    result = await db.execute(
        select(VocabEntry).where(
            VocabEntry.id == entry_id,
            VocabEntry.device_id == device_id,
        )
    )
    entry = result.scalar_one_or_none()
    if not entry:
        raise HTTPException(status_code=404, detail="Entry not found")

    await db.execute(
        delete(VocabEntry).where(VocabEntry.id == entry_id)
    )
    await db.commit()
    return {"message": "deleted"}


@router.get("/word/{word}")
async def get_word_definition(word: str):
    """查询单词释义（不加入生词本）"""
    return await lookup_word(word)


def _entry_to_dict(e: VocabEntry) -> dict:
    return {
        "id": e.id,
        "word": e.word,
        "definition": e.definition,
        "definition_zh": e.definition_zh,
        "context_sentence": e.context_sentence,
        "paper_id": e.paper_id,
        "paper_title": e.paper_title,
        "created_at": e.created_at.isoformat() if e.created_at else None,
    }
