import httpx
from typing import Optional


async def lookup_word(word: str) -> dict:
    """查询英文单词释义，返回定义和中文翻译"""
    result = {
        "word": word,
        "phonetic": None,
        "definitions": [],
        "definition_zh": None,
        "examples": [],
    }

    # 使用 Free Dictionary API
    try:
        async with httpx.AsyncClient(timeout=10) as client:
            resp = await client.get(
                f"https://api.dictionaryapi.dev/api/v2/entries/en/{word.lower()}"
            )
            if resp.status_code == 200:
                data = resp.json()
                if data and isinstance(data, list):
                    entry = data[0]
                    result["phonetic"] = entry.get("phonetic")
                    for meaning in entry.get("meanings", [])[:2]:
                        pos = meaning.get("partOfSpeech", "")
                        for defn in meaning.get("definitions", [])[:2]:
                            result["definitions"].append({
                                "pos": pos,
                                "definition": defn.get("definition", ""),
                                "example": defn.get("example"),
                            })
                            if defn.get("example"):
                                result["examples"].append(defn["example"])
    except Exception as e:
        print(f"Dictionary API error: {e}")

    # 获取中文翻译
    result["definition_zh"] = await _translate_word(word)

    return result


async def _translate_word(word: str) -> Optional[str]:
    try:
        from deep_translator import GoogleTranslator
        import asyncio
        translator = GoogleTranslator(source="en", target="zh-CN")
        return await asyncio.to_thread(translator.translate, word)
    except Exception:
        return None
