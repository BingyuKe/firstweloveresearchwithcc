from pydantic_settings import BaseSettings
from typing import List


class Settings(BaseSettings):
    DATABASE_URL: str = "sqlite+aiosqlite:///./weloveresearch.db"
    DEEPL_API_KEY: str = ""
    PUBMED_EMAIL: str = "weloveresearch@example.com"
    CORS_ORIGINS: List[str] = ["*"]

    # JWT
    SECRET_KEY: str = ""

    # 国产 AI 模型 API Key
    DEEPSEEK_API_KEY: str = ""
    QWEN_API_KEY: str = ""
    MINIMAX_API_KEY: str = ""

    class Config:
        env_file = ".env"


settings = Settings()
