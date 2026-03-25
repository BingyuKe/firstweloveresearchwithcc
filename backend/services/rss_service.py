import httpx
import feedparser
from datetime import datetime
from email.utils import parsedate_to_datetime
from typing import Optional

# 顶刊 RSS 列表
JOURNAL_RSS_FEEDS = [
    {
        "id": "nature",
        "name": "Nature",
        "name_zh": "自然",
        "impact_factor": 64.8,
        "category": "综合",
        "rss_url": "https://www.nature.com/nature.rss",
        "home_url": "https://www.nature.com/nature",
        "color": "#E63946",
    },
    {
        "id": "science",
        "name": "Science",
        "name_zh": "科学",
        "impact_factor": 56.9,
        "category": "综合",
        "rss_url": "https://www.science.org/rss/news_current.xml",
        "home_url": "https://www.science.org",
        "color": "#457B9D",
    },
    {
        "id": "nature_medicine",
        "name": "Nature Medicine",
        "name_zh": "自然·医学",
        "impact_factor": 58.7,
        "category": "医学",
        "rss_url": "https://www.nature.com/nm.rss",
        "home_url": "https://www.nature.com/nm",
        "color": "#2A9D8F",
    },
    {
        "id": "nature_biotech",
        "name": "Nature Biotechnology",
        "name_zh": "自然·生物技术",
        "impact_factor": 46.9,
        "category": "生物技术",
        "rss_url": "https://www.nature.com/nbt.rss",
        "home_url": "https://www.nature.com/nbt",
        "color": "#264653",
    },
    {
        "id": "cell",
        "name": "Cell",
        "name_zh": "细胞",
        "impact_factor": 45.5,
        "category": "生物",
        "rss_url": "https://www.cell.com/cell/rss",
        "home_url": "https://www.cell.com/cell",
        "color": "#F4A261",
    },
    {
        "id": "lancet",
        "name": "The Lancet",
        "name_zh": "柳叶刀",
        "impact_factor": 98.4,
        "category": "医学",
        "rss_url": "https://www.thelancet.com/rssfeed/lancet_current.xml",
        "home_url": "https://www.thelancet.com",
        "color": "#E76F51",
    },
    {
        "id": "nejm",
        "name": "New England Journal of Medicine",
        "name_zh": "新英格兰医学杂志",
        "impact_factor": 96.2,
        "category": "医学",
        "rss_url": "https://www.nejm.org/action/showFeed?jc=nejm&type=etoc&feed=rss",
        "home_url": "https://www.nejm.org",
        "color": "#6D6875",
    },
    {
        "id": "nature_neuroscience",
        "name": "Nature Neuroscience",
        "name_zh": "自然·神经科学",
        "impact_factor": 25.0,
        "category": "神经科学",
        "rss_url": "https://www.nature.com/neuro.rss",
        "home_url": "https://www.nature.com/neuro",
        "color": "#B5838D",
    },
    {
        "id": "nature_climate",
        "name": "Nature Climate Change",
        "name_zh": "自然·气候变化",
        "impact_factor": 30.7,
        "category": "环境",
        "rss_url": "https://www.nature.com/nclimate.rss",
        "home_url": "https://www.nature.com/nclimate",
        "color": "#52B788",
    },
    {
        "id": "pnas",
        "name": "PNAS",
        "name_zh": "美国国家科学院院刊",
        "impact_factor": 11.1,
        "category": "综合",
        "rss_url": "https://www.pnas.org/rss/current.xml",
        "home_url": "https://www.pnas.org",
        "color": "#9B2335",
    },
]


def get_all_journals() -> list[dict]:
    return JOURNAL_RSS_FEEDS


def get_journal(journal_id: str) -> Optional[dict]:
    for j in JOURNAL_RSS_FEEDS:
        if j["id"] == journal_id:
            return j
    return None


async def fetch_journal_papers(journal_id: str, max_results: int = 20) -> list[dict]:
    journal = get_journal(journal_id)
    if not journal:
        return []

    rss_url = journal["rss_url"]
    try:
        async with httpx.AsyncClient(
            timeout=15,
            headers={"User-Agent": "WeLoveResearch/1.0 (research app)"},
            follow_redirects=True,
        ) as client:
            resp = await client.get(rss_url)
            resp.raise_for_status()
            feed = feedparser.parse(resp.text)
    except Exception as e:
        print(f"RSS fetch error for {journal_id}: {e}")
        return []

    papers = []
    for entry in feed.entries[:max_results]:
        published_at = None
        if hasattr(entry, "published"):
            try:
                published_at = parsedate_to_datetime(entry.published)
            except Exception:
                pass

        # 清理 HTML 摘要
        summary = ""
        if hasattr(entry, "summary"):
            from bs4 import BeautifulSoup
            summary = BeautifulSoup(entry.summary, "lxml").get_text(separator=" ").strip()

        doi = None
        if hasattr(entry, "prism_doi"):
            doi = entry.prism_doi
        elif hasattr(entry, "dc_identifier"):
            doi = entry.dc_identifier

        paper_id = f"rss:{journal_id}:{_slugify(entry.get('id', entry.get('link', '')))}"

        papers.append({
            "id": paper_id,
            "title": entry.get("title", "").strip(),
            "abstract": summary or None,
            "authors": _parse_rss_authors(entry),
            "journal": journal["name"],
            "doi": doi,
            "url": entry.get("link", ""),
            "pdf_url": None,
            "published_at": published_at,
            "source": "rss",
            "categories": [journal["category"]],
        })

    return papers


def _parse_rss_authors(entry) -> list[str]:
    authors = []
    if hasattr(entry, "authors"):
        for a in entry.authors:
            if isinstance(a, dict) and "name" in a:
                authors.append(a["name"])
    elif hasattr(entry, "author"):
        authors = [entry.author]
    return authors


def _slugify(text: str) -> str:
    import re
    return re.sub(r"[^a-zA-Z0-9]", "_", text)[-64:]
