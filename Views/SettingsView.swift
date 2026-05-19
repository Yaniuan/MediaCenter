import SwiftUI

struct SettingsView: View {
    @AppStorage("opensubtitles_api_key") private var apiKey = ""
    @AppStorage("defaultSubtitleLanguage") private var defaultLanguage = "zh"
    @AppStorage("playbackVolume") private var playbackVolume: Double = 0.8
    @AppStorage("playbackRate") private var playbackRate: Double = 1.0
    @AppStorage("autoSaveInterval") private var autoSaveInterval: Double = 5.0
    @AppStorage("maxHistoryCount") private var maxHistoryCount: Int = 100
    @State private var showClearConfirm = false
    @State private var showClearCacheConfirm = false

    var body: some View {
        TabView {
            // Playback
            playbackTab
                .tabItem { Label("播放", systemImage: "play.rectangle") }

            // Subtitles
            subtitleTab
                .tabItem { Label("字幕", systemImage: "captions.bubble") }

            // History
            historyTab
                .tabItem { Label("历史", systemImage: "clock") }

            // About
            aboutTab
                .tabItem { Label("关于", systemImage: "info.circle") }
        }
        .frame(width: 440, height: 380)
    }

    // MARK: - Playback

    private var playbackTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SettingsSection("音量") {
                    HStack {
                        Image(systemName: "speaker.fill")
                            .foregroundStyle(.secondary)
                        Slider(value: $playbackVolume, in: 0...1)
                            .tint(.orange)
                        Text("\(Int(playbackVolume * 100))%")
                            .font(.caption).foregroundStyle(.secondary)
                            .frame(width: 36, alignment: .trailing)
                    }
                }

                SettingsSection("默认倍速") {
                    Picker("", selection: $playbackRate) {
                        ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                            Text(String(format: "%.1fx", rate)).tag(rate)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
            .padding()
        }
    }

    // MARK: - Subtitles

    private var subtitleTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SettingsSection("OpenSubtitles API") {
                    SecureField("输入 API Key", text: $apiKey)
                        .textFieldStyle(.roundedBorder)
                    Text("在 opensubtitles.com 注册可获取免费 API Key")
                        .font(.caption).foregroundStyle(.secondary)
                }

                SettingsSection("默认语言") {
                    Picker("", selection: $defaultLanguage) {
                        Text("中文").tag("zh")
                        Text("英文").tag("en")
                        Text("中英双语").tag("zh,en")
                    }
                    .pickerStyle(.segmented)
                }
            }
            .padding()
        }
    }

    // MARK: - History

    private var historyTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SettingsSection("进度保存间隔") {
                    HStack {
                        Image(systemName: "timer")
                            .foregroundStyle(.secondary)
                        Slider(value: $autoSaveInterval, in: 3...30, step: 1)
                            .tint(.orange)
                        Text("\(Int(autoSaveInterval))s")
                            .font(.caption).foregroundStyle(.secondary)
                            .frame(width: 30, alignment: .trailing)
                    }
                    Text("播放中每隔此时间自动保存当前进度")
                        .font(.caption).foregroundStyle(.secondary)
                }

                SettingsSection("最大历史条数") {
                    Stepper("\(maxHistoryCount) 条", value: $maxHistoryCount, in: 20...500, step: 20)
                }

                SettingsSection("数据管理") {
                    Button(role: .destructive) {
                        showClearConfirm = true
                    } label: {
                        Label("清空播放历史", systemImage: "trash")
                    }
                    .confirmationDialog("确定清空全部播放历史？", isPresented: $showClearConfirm) {
                        Button("清空", role: .destructive) {
                            UserDefaults.standard.removeObject(forKey: "history_data")
                        }
                        Button("取消", role: .cancel) {}
                    }

                    Button {
                        showClearCacheConfirm = true
                    } label: {
                        Label("清空首页缓存", systemImage: "xmark.bin")
                    }
                    .confirmationDialog("确定清空首页缓存？下次启动需重新加载。", isPresented: $showClearCacheConfirm) {
                        Button("清空", role: .destructive) {
                            UserDefaults.standard.removeObject(forKey: "home_categories_cache")
                            UserDefaults.standard.removeObject(forKey: "home_cache_timestamp")
                        }
                        Button("取消", role: .cancel) {}
                    }
                }
            }
            .padding()
        }
    }

    // MARK: - About

    private var aboutTab: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "play.rectangle.on.rectangle")
                .font(.system(size: 48))
                .foregroundStyle(.orange)

            Text("MediaCenter")
                .font(.title).fontWeight(.bold)
            Text("版本 1.0")
                .font(.caption).foregroundStyle(.secondary)
            Text("聚合多源影视播放器")
                .font(.body).foregroundStyle(.secondary)
            Text("macOS 14+")
                .font(.caption2).foregroundStyle(.tertiary)

            Spacer()

            Text("数据来源于各 TVBox 公开API接口")
                .font(.caption2).foregroundStyle(.tertiary)

            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Settings Section

struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline).fontWeight(.semibold)
                .foregroundStyle(.secondary)
            content()
        }
    }
}
