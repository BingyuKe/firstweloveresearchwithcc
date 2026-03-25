import httpx
from datetime import datetime
from typing import Optional
from config import settings

PUBMED_SEARCH = "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esearch.fcgi"
PUBMED_FETCH = "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/efetch.fcgi"
PUBMED_SUMMARY = "https://eutils.ncbi.nlm.nih.gov/entrez/eutils/esummary.fcgi"


async def search_papers(query: str, max_results: int = 20, start: int = 0) -> list[dict]:
    async with httpx.AsyncClient(timeout=30) as client:
        # Step 1: 搜索获取 PMIDs
        search_params = {
            "db": "pubmed",
            "term": query,
            "retmax": max_results,
            "retstart": start,
            "retmode": "json",
            "sort": "date",
            "tool": "weloveresearch",
            "email": settings.PUBMED_EMAIL,
        }
        resp = await client.get(PUBMED_SEARCH, params=search_params)
        resp.raise_for_status()
        data = resp.json()
        pmids = data.get("esearchresult", {}).get("idlist", [])

        if not pmids:
            return []

        # Step 2: 获取摘要信息
        summary_params = {
            "db": "pubmed",
            "id": ",".join(pmids),
            "retmode": "json",
            "tool": "weloveresearch",
            "email": settings.PUBMED_EMAIL,
        }
        summary_resp = await client.get(PUBMED_SUMMARY, params=summary_params)
        summary_resp.raise_for_status()
        summary_data = summary_resp.json()

    return _parse_summaries(summary_data, pmids)


def _parse_summaries(data: dict, pmids: list[str]) -> list[dict]:
    result = data.get("result", {})
    papers = []

    for pmid in pmids:
        doc = result.get(pmid)
        if not doc:
            continue

        authors = [
            a.get("name", "")
            for a in doc.get("authors", [])
            if a.get("authtype") == "Author"
        ]

        pub_date_str = doc.get("pubdate", "")
        published_at = _parse_pubmed_date(pub_date_str)

        source = doc.get("source", "")
        doi = None
        for aid in doc.get("articleids", []):
            if aid.get("idtype") == "doi":
                doi = aid.get("value")

        papers.append({
            "id": f"pmid:{pmid}",
            "title": doc.get("title", ""),
            "abstract": None,  # summary API 不含摘要，需要另外获取
            "authors": authors,
            "journal": source,
            "doi": doi,
            "url": f"https://pubmed.ncbi.nlm.nih.gov/{pmid}/",
            "pdf_url": None,
            "published_at": published_at,
            "source": "pubmed",
            "categories": doc.get("meshheadings", []),
        })

    return papers


async def get_abstract(pmid: str) -> Optional[str]:
    async with httpx.AsyncClient(timeout=30) as client:
        params = {
            "db": "pubmed",
            "id": pmid,
            "retmode": "xml",
            "rettype": "abstract",
            "tool": "weloveresearch",
            "email": settings.PUBMED_EMAIL,
        }
        resp = await client.get(PUBMED_FETCH, params=params)
        resp.raise_for_status()

    import xml.etree.ElementTree as ET
    try:
        root = ET.fromstring(resp.text)
        abstract_texts = root.findall(".//AbstractText")
        if abstract_texts:
            return " ".join(
                (elem.text or "") for elem in abstract_texts if elem.text
            )
    except Exception:
        pass
    return None


def _parse_pubmed_date(date_str: str) -> Optional[datetime]:
    for fmt in ("%Y %b %d", "%Y %b", "%Y"):
        try:
            return datetime.strptime(date_str.strip(), fmt)
        except ValueError:
            continue
    return None
