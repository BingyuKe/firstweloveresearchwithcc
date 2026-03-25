import hashlib
import asyncio
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from models.paper import TranslationCache


def _hash(text: str) -> str:
    return hashlib.md5(text.encode()).hexdigest()


async def translate_text(text: str, db: AsyncSession) -> str:
    if not text or not text.strip():
        return text

    text_hash = _hash(text)

    # 先查缓存
    result = await db.execute(
        select(TranslationCache).where(TranslationCache.source_text_hash == text_hash)
    )
    cached = result.scalar_one_or_none()
    if cached:
        return cached.translated_text

    # 调用翻译
    translated = await _do_translate(text)

    # 存入缓存
    cache_entry = TranslationCache(
        source_text_hash=text_hash,
        source_text=text[:4000],
        translated_text=translated,
    )
    db.add(cache_entry)
    await db.commit()

    return translated


async def _do_translate(text: str) -> str:
    try:
        from deep_translator import GoogleTranslator
        # 分块翻译（Google 免费版限制 5000 字符）
        chunks = _split_text(text, max_chars=4500)
        translated_chunks = []
        for chunk in chunks:
            translator = GoogleTranslator(source="en", target="zh-CN")
            result = await asyncio.to_thread(translator.translate, chunk)
            translated_chunks.append(result or chunk)
        return "".join(translated_chunks)
    except Exception as e:
        print(f"Translation error: {e}")
        return text


def _split_text(text: str, max_chars: int = 4500) -> list[str]:
    if len(text) <= max_chars:
        return [text]
    chunks = []
    sentences = text.replace("\n", " \n ").split(". ")
    current = ""
    for s in sentences:
        if len(current) + len(s) + 2 > max_chars:
            if current:
                chunks.append(current.strip())
            current = s + ". "
        else:
            current += s + ". "
    if current:
        chunks.append(current.strip())
    return chunks if chunks else [text[:max_chars]]


async def translate_paragraphs(paragraphs: list[str], db: AsyncSession) -> list[str]:
    tasks = [translate_text(p, db) for p in paragraphs]
    results = []
    # 顺序执行避免频率限制
    for task in tasks:
        results.append(await task)
    return results
