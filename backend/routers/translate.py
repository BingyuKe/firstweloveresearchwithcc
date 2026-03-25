from fastapi import APIRouter, Depends
from pydantic import BaseModel
from sqlalchemy.ext.asyncio import AsyncSession
from database import get_db
from services.translator import translate_text

router = APIRouter(prefix="/translate", tags=["translate"])


class TranslateRequest(BaseModel):
    text: str


@router.post("")
async def translate(req: TranslateRequest, db: AsyncSession = Depends(get_db)):
    """翻译文本（带缓存）"""
    translated = await translate_text(req.text, db)
    return {"original": req.text, "translated": translated}
