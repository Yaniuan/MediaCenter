# MediaCenter — 跨平台影视聚合中心

<div align="center">

![Platform](https://img.shields.io/badge/platform-macOS%2014%2B%20%7C%20Windows%2010%2B-orange)
![Swift](https://img.shields.io/badge/swift-5.9-blue)
![Electron](https://img.shields.io/badge/electron-42-blue)
![License](https://img.shields.io/badge/license-MIT-green)

**暗色主题｜多源影视聚合｜IPTV 直播｜多平台 WebView 常驻｜消息通知**

</div>

---

## 📦 下载

| 平台 | 版本 | 下载 |
|------|------|------|
| macOS (Apple Silicon) | Swift 原生 | [MediaCenter-1.0.0.dmg](https://github.com/YikR/MediaCenter/releases/download/v1.0.1/MediaCenter-1.0.0.dmg) (3.5MB) |
| macOS / Windows | Electron 跨平台 | [查看构建说明](electron/README.md) |

> Windows 用户请参考 [electron/README.md](electron/README.md) 自行构建。需要 Node.js 18+。

---

## ✨ 功能

### 🎬 多源影视聚合
- TVBox 协议兼容（饭太硬等多仓/单仓 JSON 源）
- 多源实时搜索，智能去重
- 分类浏览：电影 / 电视剧 / 综艺 / 动漫

### 📺 IPTV 直播
- 内置多套 M3U 直播源
- 频道分组：CCTV / 卫视 / 地方 / 体育
- 分组内搜索、实时切换

### 🌐 WebView 平台（持久化）
- **抖音 / B站 / GitHub / Google / Bing / 知乎** — 常驻不销毁
- 多标签页（GitHub/Google/Bing）+ 右键重命名
- 虎牙 / 斗鱼 — 切出释放

### 🎥 播放器
- HLS / MP4 / MKV 流媒体
- 进度控制、音量、倍速
- 自动续播

### 📝 字幕
- 内嵌字幕 + 外挂 .srt/.ass
- OpenSubtitles 在线搜索
- 字体大小、延迟微调

### 🔔 消息中心
- 未读角标 + 已读持久化
- GitHub Releases 同步（Token AES-256 加密内置）
- 滑动删除 / 清空

### 🔖 收藏 & 历史
- 一键收藏 / 播放历史记录

---

## 🚀 构建

### Swift 原生版 (macOS)
```bash
git clone https://github.com/YikR/MediaCenter.git
cd MediaCenter
bash build_app.sh
```

### Electron 跨平台版 (macOS / Windows)
```bash
cd electron
npm install
npm start
```
详见 [electron/README.md](electron/README.md)

---

## 🏗️ 架构

```
MediaCenter/
├── App/                       # @main 入口
├── Models/                    # 数据模型
├── Providers/                 # TVBox 数据源
├── Services/                  # GitHub/Crypto/网络
├── ViewModels/                # @Observable MVVM
├── Views/                     # SwiftUI 视图
├── Utils/                     # M3U 解析等工具
├── Resources/                 # 内置源配置
├── electron/                  # Electron 跨平台版
└── Package.swift
```

---

## 🛠️ 技术栈

| 技术 | 用途 |
|------|------|
| SwiftUI / AppKit | macOS 原生 UI |
| Electron | Windows/macOS 跨平台 |
| WebKit / webview | 内嵌平台 |
| CryptoKit | Token 加密 |
| SwiftSoup | HTML 解析 |
| GitHub API | Releases 同步 |

---

## 📄 License

MIT
