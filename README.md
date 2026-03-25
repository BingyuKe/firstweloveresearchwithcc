# 我爱科研 (WeLoveResearch)

科研论文双语阅读 App —— 看 Nature 等顶刊，双语对照，边读边积累生词。

## 项目结构

```
weloveresearch/
├── backend/        # Python FastAPI 后端
└── app/            # Flutter 跨平台前端
```

---

## 快速启动

### 1. 启动后端

**环境要求**: Python 3.10+

```bash
cd backend

# 安装依赖
pip install -r requirements.txt

# 复制配置（可选）
cp .env.example .env

# 启动服务
uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

启动后访问 http://localhost:8000/docs 查看 API 文档。

---

### 2. 启动 Flutter App

**环境要求**: Flutter 3.22+

```bash
cd app

# 安装依赖
flutter pub get

# 运行（Android 模拟器 / iOS 模拟器 / 真机）
flutter run

# 指定设备
flutter run -d android
flutter run -d ios
```

**配置 API 地址**：
- Android 模拟器：默认已配置 `http://10.0.2.2:8000`（可访问本机）
- iOS 模拟器：修改 `lib/config/api_config.dart` 改为 `http://localhost:8000`
- 真机调试：改为你电脑的局域网 IP，如 `http://192.168.1.100:8000`

---

## 功能说明

| 功能 | 说明 |
|------|------|
| **期刊浏览** | Nature、Science、Cell、Lancet 等 10 本顶刊的最新文章 |
| **论文搜索** | 搜索 arXiv 和 PubMed 数百万篇论文 |
| **双语阅读** | 英文原文 + 中文翻译段落对齐展示 |
| **点词查词** | 长按英文单词，弹出词义卡片（含中英释义） |
| **生词本** | 一键收藏单词，记录来源论文和原文语境，左滑删除 |

---

## 技术选型

| 层 | 技术 | 说明 |
|----|------|------|
| 前端 | Flutter | iOS / Android / 鸿蒙 跨平台 |
| 后端 | FastAPI + SQLAlchemy | Python 异步 API |
| 数据库 | SQLite（可升级 PostgreSQL） | 翻译缓存 + 生词本 |
| 论文来源 | arXiv API、PubMed API、RSS | 全部开放获取，无版权风险 |
| 翻译 | Google Translate（deep-translator） | 免费，支持切换 DeepL |
| 词义 | Free Dictionary API | 免费英英词典 |

---

## 上架注意事项

### App Store（iOS）
1. 需要 Apple Developer 账号（$99/年）
2. 在 `ios/Runner/Info.plist` 添加网络权限描述
3. 使用 Xcode Archive 打包后通过 TestFlight 测试

### Google Play（Android）
1. 需要 Google Play Developer 账号（$25 一次性）
2. `flutter build appbundle --release` 生成 AAB
3. 在 Play Console 上传

### 鸿蒙（HarmonyOS Next）
1. 方案一：使用 Flutter OpenHarmony 社区版重新编译
2. 方案二：将项目迁移到 UniApp（改动较大）

---

## 后续可扩展功能

- [ ] 用户账号体系（生词本跨设备同步）
- [ ] 机构账号登录（获取付费全文）
- [ ] 论文收藏夹 / 阅读历史
- [ ] 文字转语音（练习英语听力）
- [ ] 艾宾浩斯记忆复习（生词本复习提醒）
- [ ] 切换翻译引擎（DeepL / Claude AI）
- [ ] 离线缓存（已读论文离线可用）
