# MediaCenter — macOS 影视聚合 + 字幕播放应用

<div align="center">

![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-orange)
![Swift](https://img.shields.io/badge/swift-6.1-blue)
![License](https://img.shields.io/badge/license-MIT-green)

**暗色 Apple TV 风格｜多源聚合｜智能字幕｜VLCKit 播放**

</div>

---

## ✨ 功能特性

### 🎬 多源影视聚合
- **TVBox 协议支持** — 兼容饭太硬等多仓/单仓 JSON 配置源
- **多源实时搜索** — 输入关键词，聚合所有源结果并去重
- **分类浏览** — 按电影/电视剧/综艺/动漫分类横向滚动推荐
- **源管理** — 动态添加/删除源，一键健康检测

### 🎥 播放器（基于 VLCKit）
- 支持 m3u8 / mp4 / mkv 流媒体和本地文件
- 播放控制：进度、音量、倍速（0.5x-3x）
- 自动续播：记录每个影片的播放进度

### 📝 字幕功能（核心亮点）
- **内嵌字幕** — VLCKit 自动检测视频内嵌字幕轨道
- **外挂字幕** — 手动加载 .srt / .ass / .ssa，同目录自动匹配
- **在线字幕** — 集成 OpenSubtitles API，根据影片名+年份搜索
- **字幕样式** — 字体大小调节、延迟微调（±5s，步进 0.5s）、位置切换

### 🔖 数据持久化
- 一键收藏影片
- 自动记录播放历史
- 播放进度记忆（续播）

---

## 📸 界面预览

| 首页 | 搜索 | 详情 | 播放器 |
|:---:|:---:|:---:|:---:|
| 横向分类推荐 | 多源聚合结果 | 剧集列表+线路切换 | 播放控制+字幕设置 |

---

## 🏗️ 项目架构

```
MediaCenter/
├── App/                    # @main 入口 + AppDelegate
├── Models/                 # 数据模型（MediaItem/Episode/SubtitleEntry...）
├── Providers/              # 数据源协议 + TVBox 实现
│   ├── ResourceProvider    # 源统一接口协议
│   ├── TVBoxConfigParser   # TVBox JSON 配置解析器
│   ├── TVBoxSourceProvider # TVBox API 网络请求实现
│   └── SourceManager       # 源管理（添加/删除/健康检测/持久化）
├── Services/               # 网络/字幕/缓存服务
│   ├── NetworkService      # URLSession + 限速 + 重试
│   ├── SubtitleService     # OpenSubtitles API 集成
│   ├── SubtitleManager     # VLCKit 字幕封装
│   ├── CacheService        # NSCache + 磁盘图片缓存
│   └── HTMLParser          # SwiftSoup 封装
├── ViewModels/             # MVVM ViewModel 层（@Observable）
├── Views/                  # SwiftUI 视图层
│   ├── ContentView         # NavigationSplitView 根布局
│   ├── HomeView            # 首页分类推荐行
│   ├── SearchView          # 搜索界面
│   ├── DetailView          # 影片详情 + 剧集列表
│   ├── PlayerView          # VLCKit 播放器（NSViewRepresentable）
│   ├── PlayerControlsView  # 播放控制栏
│   ├── SubtitlePanelView   # 字幕设置面板
│   └── SettingsView        # 设置（API Key / 源管理）
├── Utils/                  # 工具扩展
├── Scripts/                # 构建脚本
└── Package.swift           # SPM 依赖配置
```

---

## 🚀 快速开始

### 环境要求

- macOS 14.0+
- Xcode 15.0+ / Command Line Tools
- Swift 5.9+

### 基础构建（不含 VLCKit）

```bash
git clone https://github.com/你的用户名/MediaCenter.git
cd MediaCenter
swift build
swift run
```

### 启用 VLCKit（完整播放功能）

1. 安装 VLC 播放器：
```bash
brew install --cask vlc
```

2. 编辑 `Package.swift`，取消两行注释：
```swift
.package(url: "https://github.com/videolan/vlckit-spm", from: "3.6.0"),
// ...
.product(name: "VLCKit", package: "vlckit-spm"),
```

3. 重新编译：
```bash
swift build
swift run
```

### 配置 OpenSubtitles

1. 注册 [opensubtitles.com](https://www.opensubtitles.com) 账号
2. 获取免费 API Key（每天 20 次请求）
3. 在应用内 **设置 → 字幕** 填入 API Key

---

## 📦 默认源

应用内置默认源：`http://www.饭太硬.com/tv`

可在 **源管理** 面板中添加更多 TVBox 兼容源。

---

## 🛠️ 技术栈

| 技术 | 用途 |
|------|------|
| SwiftUI | UI 框架 |
| VLCKit | 视频播放引擎 |
| SwiftSoup | HTML 解析 |
| OpenSubtitles API | 在线字幕搜索 |
| UserDefaults + Codable | 本地持久化 |
| URLSession + async/await | 网络层 |

---

## 📄 License

MIT License

---

*Made with ❤️ for macOS*
