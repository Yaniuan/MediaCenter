# MediaCenter — macOS 影视聚合中心

<div align="center">

![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-orange)
![Swift](https://img.shields.io/badge/swift-5.9-blue)
![License](https://img.shields.io/badge/license-MIT-green)

**暗色 Apple TV 风格｜多源影视聚合｜IPTV 直播｜内嵌 WebView 平台｜消息通知**

</div>

---

## ✨ 功能

### 🎬 多源影视聚合
- TVBox 协议兼容（饭太硬等多仓/单仓 JSON 源）
- 多源实时搜索，智能去重
- 分类浏览：电影 / 电视剧 / 综艺 / 动漫横向滚动推荐
- 源动态管理：添加/删除/一键健康检测

### 📺 IPTV 直播
- 内置多套 M3U 直播源，支持自定义 URL
- 频道分组：CCTV / 卫视 / 地方 / 体育 / 少儿
- 分组分组内搜索、实时切换

### 🌐 WebView 平台（持久化）
- **抖音 / GitHub / 知乎 / B站** — WebView 常驻，切换不销毁
- **虎牙 / 斗鱼 / 微博** — 切出即释放资源
- 标签页可拖拽排序（右键菜单）

### 🎥 播放器
- HLS / MP4 / MKV 流媒体和本地文件
- 进度控制、音量、倍速（0.5x - 3x）
- 自动续播：记录每个影片的播放进度

### 📝 字幕
- 内嵌字幕自动检测
- 外挂 .srt / .ass / .ssa 手动加载，同目录自动匹配
- OpenSubtitles 在线搜索
- 字体大小、延迟微调（±5s，步进 0.5s）、位置切换

### 🔔 消息中心
- 首页右上角铃铛按钮 + 未读角标
- 消息已读状态持久化
- 滑动删除 / 逐条删除 / 一键清空
- **GitHub Releases 同步** — 自动拉取本仓库更新通知
  - Token 经 AES-256-GCM 加密内置，运行时解密
  - 无需手动配置，一键同步

### 🔖 收藏 & 历史
- 一键收藏影片，跨设备同步计划中
- 自动记录播放历史，带进度记忆

---

## 🏗️ 项目架构

```
MediaCenter/
├── App/                       # @main 入口
├── Models/                    # 数据模型
│   ├── MediaItem / Episode / PlaySource
│   ├── Category / SourceConfig / SubtitleEntry
│   └── Message                # 消息模型
├── Providers/                 # TVBox 数据源
│   ├── ResourceProvider       # 源接口协议
│   ├── SourceManager          # 源增删/检测/持久化
│   └── TVBoxConfigParser      # JSON 配置解析
├── Services/                  # 服务层
│   ├── GitHubService          # GitHub Releases API
│   ├── CryptoUtil             # AES-256-GCM 加解密
│   ├── Secrets                # Token 密文存储（不提交 Git）
│   └── NetworkService         # URLSession 封装
├── ViewModels/                # MVVM ViewModel（@Observable）
│   ├── HomeViewModel / SearchViewModel
│   ├── PlayerViewModel / FavoritesViewModel
│   ├── DetailViewModel / SubtitleViewModel
│   └── MessagesViewModel      # 消息中心
├── Views/                     # SwiftUI 视图
│   ├── ContentView            # 侧边栏 + 主区域 ZStack
│   ├── HomeView               # 首页分类推荐 + 搜索
│   ├── SearchView             # 搜索结果
│   ├── DetailView             # 影片详情 + 剧集列表
│   ├── PlayerView / PlayerControlsView
│   ├── MediaView              # IPTV + WebView 平台
│   ├── MessagesSheetView      # 消息 Sheet
│   ├── SidebarView / SettingsView
│   └── HistoryView / FavoritesView / SourceManagerView
├── Utils/                     # 工具扩展（M3U 解析等）
├── Resources/                 # 内置配置
│   ├── default_sources.json   # 默认影视源
│   └── m3u_sources.json       # 默认直播源
└── Package.swift              # SPM 依赖
```

---

## 🚀 快速开始

### 环境

- macOS 14.0+
- Xcode 15+ / Command Line Tools
- Swift 5.9+

### 构建

```bash
git clone https://github.com/YikR/MediaCenter.git
cd MediaCenter
bash build_app.sh
```

构建完成后自动生成 `.app` 并启动。

### 配置 OpenSubtitles

1. 注册 [opensubtitles.com](https://www.opensubtitles.com)
2. 获取免费 API Key（每天 20 次）
3. 应用内 **设置 → 字幕** 填入

---

## 📦 数据源

内置默认 TVBox 源和 M3U 直播源。可在 **源管理** 面板中动态添加更多兼容源。

---

## 🛠️ 技术栈

| 技术 | 用途 |
|------|------|
| SwiftUI | UI 框架 |
| WebKit | 内嵌 WebView（抖音/B站/知乎/GitHub） |
| CryptoKit | AES-256-GCM Token 加密 |
| SwiftSoup | HTML 解析 |
| OpenSubtitles API | 在线字幕搜索 |
| GitHub Releases API | 更新消息同步 |
| UserDefaults + Codable | 本地持久化 |
| URLSession + async/await | 网络层 |

---

## 📄 License

MIT License
