from sqlalchemy.ext.asyncio import create_async_engine, AsyncSession, async_sessionmaker
from sqlalchemy.orm import DeclarativeBase
from config import settings

engine = create_async_engine(settings.DATABASE_URL, echo=False)
AsyncSessionLocal = async_sessionmaker(engine, expire_on_commit=False)


class Base(DeclarativeBase):
    pass


async def get_db():
    async with AsyncSessionLocal() as session:
        yield session


async def init_db():
    async with engine.begin() as conn:
        from models import paper, vocab, user  # noqa: F401
        await conn.run_sync(Base.metadata.create_all)

        # 轻量级迁移：对已存在的旧表补充新列（SQLite 开发期用）
        # SQLite 的 ADD COLUMN 不支持 IF NOT EXISTS，失败则忽略
        _migrations = [
            "ALTER TABLE post_comments ADD COLUMN parent_id INTEGER REFERENCES post_comments(id)",
        ]
        for stmt in _migrations:
            try:
                await conn.exec_driver_sql(stmt)
            except Exception:
                pass  # 列已存在
