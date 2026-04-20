from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from contextlib import asynccontextmanager
from database import init_db
from config import settings
from routers import journals, papers, translate, vocab, auth, ai_chat, uploads, community, matching, messaging, follows, notifications


@asynccontextmanager
async def lifespan(app: FastAPI):
    await init_db()
    yield


app = FastAPI(
    title="我们爱科研 API",
    description="科研论文双语阅读平台后端",
    version="1.0.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth.router)
app.include_router(journals.router)
app.include_router(papers.router)
app.include_router(translate.router)
app.include_router(vocab.router)
app.include_router(ai_chat.router)
app.include_router(uploads.router)
app.include_router(community.router)
app.include_router(matching.router)
app.include_router(messaging.router)
app.include_router(follows.router)
app.include_router(notifications.router)


@app.get("/")
async def root():
    return {"message": "我们爱科研 API", "version": "1.0.0"}


@app.get("/health")
async def health():
    return {"status": "ok"}
