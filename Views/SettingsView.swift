import SwiftUI

struct SettingsView: View {
    @AppStorage("opensubtitles_api_key") private var apiKey = ""
    @AppStorage("defaultSubtitleLanguage") private var defaultLanguage = "zh"
    @AppStorage("defaultSourceURL") private var defaultSourceURL = AppConstants.defaultSourceURL

    var body: some View {
        TabView {
            // General
            VStack(alignment: .leading, spacing: 16) {
                Text("通用")
                    .font(.headline)

                TextField("默认源URL:", text: $defaultSourceURL)
                    .textFieldStyle(.roundedBorder)

                Text("每次启动时自动加载此源的配置")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .tabItem { Label("通用", systemImage: "gear") }

            // Subtitles
            VStack(alignment: .leading, spacing: 16) {
                Text("字幕")
                    .font(.headline)

                SecureField("OpenSubtitles API Key:", text: $apiKey)
                    .textFieldStyle(.roundedBorder)

                Text("在 opensubtitles.com 注册获取免费 API Key（每天20次请求）")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("默认字幕语言:", selection: $defaultLanguage) {
                    Text("中文").tag("zh")
                    Text("英文").tag("en")
                    Text("双语").tag("zh,en")
                }
                .pickerStyle(.menu)
            }
            .padding()
            .tabItem { Label("字幕", systemImage: "captions.bubble") }
        }
        .frame(width: 400, height: 300)
    }
}
