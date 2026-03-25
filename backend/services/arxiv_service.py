import httpx
import xml.etree.ElementTree as ET
from datetime import datetime
from typing import Optional


ARXIV_API = "https://export.arxiv.org/api/query"
NS = {
    "atom": "http://www.w3.org/2005/Atom",
    "arxiv": "http://arxiv.org/schemas/atom",
    "opensearch": "http://a9.com/-/spec/opensearch/1.1/",
}

# arXiv 分类映射到学科领域
CATEGORY_MAP = {
    "cs.AI": "人工智能",
    "cs.LG": "机器学习",
    "cs.CV": "计算机视觉",
    "cs.CL": "自然语言处理",
    "cs.RO": "机器人",
    "physics.gen-ph": "物理学",
    "quant-ph": "量子物理",
    "cond-mat": "凝聚态物理",
    "math.CO": "数学",
    "q-bio": "定量生物学",
    "econ": "经济学",
    "stat.ML": "统计机器学习",
}


async def search_papers(
    query: str = "all:nature",
    category: Optional[str] = None,
    max_results: int = 20,
    start: int = 0,
) -> list[dict]:
    params = {
        "search_query": f"cat:{category}" if category else query,
        "start": start,
        "max_results": max_results,
        "sortBy": "submittedDate",
        "sortOrder": "descending",
    }
    async with httpx.AsyncClient(timeout=30) as client:
        resp = await client.get(ARXIV_API, params=params)
        resp.raise_for_status()

    return _parse_arxiv_response(resp.text)


async def get_paper(arxiv_id: str) -> Optional[dict]:
    params = {"id_list": arxiv_id, "max_results": 1}
    async with httpx.AsyncClient(timeout=30) as client:
        resp = await client.get(ARXIV_API, params=params)
        resp.raise_for_status()

    papers = _parse_arxiv_response(resp.text)
    return papers[0] if papers else None


async def fetch_full_text(arxiv_id: str) -> list[str]:
    """
    从 arXiv HTML 页面抓取全文段落。
    arxiv_id 形如 '2603.09872'，不含 'arxiv:' 前缀。
    返回段落列表，失败则返回空列表。
    """
    from bs4 import BeautifulSoup
    url = f"https://arxiv.org/html/{arxiv_id}"
    try:
        async with httpx.AsyncClient(timeout=20, follow_redirects=True, headers={
            "User-Agent": "WeLoveResearch/1.0"
        }) as client:
            resp = await client.get(url)
            if resp.status_code != 200:
                return []
    except Exception:
        return []

    soup = BeautifulSoup(resp.text, "lxml")

    # 移除参考文献、附录等非正文区域
    for tag in soup.select(".ltx_bibliography, .ltx_appendix, figure, .ltx_figure"):
        tag.decompose()

    paragraphs = []
    for p in soup.select("section p, .ltx_para p, article p"):
        text = p.get_text(separator=" ").strip()
        # 过滤太短的段落（通常是标签、注释）
        if len(text) > 80:
            paragraphs.append(text)

    return paragraphs


def _parse_arxiv_response(xml_text: str) -> list[dict]:
    root = ET.fromstring(xml_text)
    papers = []

    for entry in root.findall("atom:entry", NS):
        paper_id_raw = entry.findtext("atom:id", "", NS) or ""
        arxiv_id = paper_id_raw.split("/abs/")[-1].split("v")[0]

        title_elem = entry.find("atom:title", NS)
        title = (title_elem.text or "").replace("\n", " ").strip() if title_elem is not None else ""

        abstract_elem = entry.find("atom:summary", NS)
        abstract = (abstract_elem.text or "").replace("\n", " ").strip() if abstract_elem is not None else ""

        authors = []
        for author in entry.findall("atom:author", NS):
            name_elem = author.find("atom:name", NS)
            if name_elem is not None and name_elem.text:
                authors.append(name_elem.text)

        published_str = entry.findtext("atom:published", "", NS) or ""
        try:
            published_at = datetime.fromisoformat(published_str.replace("Z", "+00:00"))
        except Exception:
            published_at = None

        categories = [
            link.get("term", "")
            for link in entry.findall("atom:category", NS)
        ]

        pdf_url = None
        for link in entry.findall("atom:link", NS):
            if link.get("title") == "pdf":
                pdf_url = link.get("href")

        doi_elem = entry.find("arxiv:doi", NS)
        doi = doi_elem.text if doi_elem is not None else None

        papers.append({
            "id": f"arxiv:{arxiv_id}",
            "title": title,
            "abstract": abstract,
            "authors": authors,
            "journal": "arXiv",
            "doi": doi,
            "url": f"https://arxiv.org/abs/{arxiv_id}",
            "pdf_url": pdf_url,
            "published_at": published_at,
            "source": "arxiv",
            "categories": categories,
        })

    return papers
