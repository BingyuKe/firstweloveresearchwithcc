from fastapi import APIRouter, HTTPException, Depends, UploadFile, File
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select
from database import get_db
from models.user import User, UserUpload
from routers.auth import get_current_user
import aiofiles
import os
import uuid

router = APIRouter(prefix="/uploads", tags=["uploads"])

UPLOAD_DIR = "uploaded_files"
MAX_FILE_SIZE = 50 * 1024 * 1024  # 50MB
ALLOWED_TYPES = {
    "application/pdf": "pdf",
    "text/plain": "txt",
    "text/markdown": "md",
    "application/epub+zip": "epub",
}

os.makedirs(UPLOAD_DIR, exist_ok=True)


async def _extract_text(file_path: str, file_type: str) -> str:
    """从文件中提取纯文本"""
    if file_type == "pdf":
        try:
            import pdfplumber
            text_parts = []
            with pdfplumber.open(file_path) as pdf:
                for page in pdf.pages[:50]:  # 最多读前50页
                    text = page.extract_text()
                    if text:
                        text_parts.append(text)
            return "\n\n".join(text_parts)
        except Exception:
            pass
    elif file_type in ("txt", "md"):
        async with aiofiles.open(file_path, "r", encoding="utf-8", errors="ignore") as f:
            return await f.read()
    return ""


@router.post("")
async def upload_file(
    file: UploadFile = File(...),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """上传学术文件（PDF、TXT、MD）"""
    content_type = file.content_type or ""
    file_type = ALLOWED_TYPES.get(content_type)

    # 按文件名后缀推断类型
    if not file_type and file.filename:
        ext = file.filename.rsplit(".", 1)[-1].lower()
        if ext in ("pdf", "txt", "md", "epub"):
            file_type = ext

    if not file_type:
        raise HTTPException(status_code=400, detail="不支持的文件类型，请上传 PDF/TXT/MD")

    # 读取文件内容
    data = await file.read()
    if len(data) > MAX_FILE_SIZE:
        raise HTTPException(status_code=400, detail="文件过大，最大支持 50MB")

    # 保存文件
    unique_name = f"{uuid.uuid4().hex}.{file_type}"
    file_path = os.path.join(UPLOAD_DIR, unique_name)
    async with aiofiles.open(file_path, "wb") as f:
        await f.write(data)

    # 提取文本
    content = await _extract_text(file_path, file_type)

    # 生成简短摘要（取前500字）
    summary = content[:500].strip() if content else None

    upload = UserUpload(
        user_id=current_user.id,
        filename=unique_name,
        original_name=file.filename or unique_name,
        file_type=file_type,
        file_size=len(data),
        content=content[:100000] if content else None,  # 限制存储长度
        summary=summary,
    )
    db.add(upload)
    await db.commit()
    await db.refresh(upload)

    # RAG 索引：将文档切块并存入向量数据库
    chunk_count = 0
    if content:
        try:
            from services.rag_service import index_document
            chunk_count = index_document(
                user_id=current_user.id,
                upload_id=upload.id,
                filename=upload.original_name,
                content=content,
            )
        except Exception as e:
            # 索引失败不影响上传
            import logging
            logging.warning(f"RAG indexing failed for upload {upload.id}: {e}")

    return {
        "id": upload.id,
        "original_name": upload.original_name,
        "file_type": upload.file_type,
        "file_size": upload.file_size,
        "summary": upload.summary,
        "chunks_indexed": chunk_count,
        "created_at": upload.created_at.isoformat(),
    }


@router.get("")
async def list_uploads(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """获取用户上传的所有文件"""
    result = await db.execute(
        select(UserUpload)
        .where(UserUpload.user_id == current_user.id)
        .order_by(UserUpload.created_at.desc())
    )
    uploads = result.scalars().all()
    return [
        {
            "id": u.id,
            "original_name": u.original_name,
            "file_type": u.file_type,
            "file_size": u.file_size,
            "summary": u.summary,
            "created_at": u.created_at.isoformat(),
        }
        for u in uploads
    ]


@router.delete("/{upload_id}")
async def delete_upload(
    upload_id: int,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(UserUpload).where(
            UserUpload.id == upload_id,
            UserUpload.user_id == current_user.id,
        )
    )
    upload = result.scalar_one_or_none()
    if not upload:
        raise HTTPException(status_code=404, detail="文件不存在")

    # 删除向量索引
    try:
        from services.rag_service import delete_document
        delete_document(user_id=current_user.id, upload_id=upload.id)
    except Exception:
        pass

    # 删除磁盘文件
    file_path = os.path.join(UPLOAD_DIR, upload.filename)
    if os.path.exists(file_path):
        os.remove(file_path)

    await db.delete(upload)
    await db.commit()
    return {"ok": True}
