import SwiftUI

struct SettingsView: View {
    @Environment(PlayerViewModel.self) private var playerViewModel
    @AppStorage("opensubtitles_api_key") private var apiKey = ""
    @AppStorage("defaultSubtitleLanguage") private var defaultLanguage = "zh"
    @AppStorage("playbackVolume") private var playbackVolume: Double = 0.8
    @AppStorage("playbackRate") private var playbackRate: Double = 1.0
    @AppStorage("autoSaveInterval") private var autoSaveInterval: Double = 5.0
    @AppStorage("maxHistoryCount") private var maxHistoryCount: Int = 100
    @State private var clearHistory = false
    @State private var clearCache = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {

                // 播放
                GroupBox("播放") {
                    VStack(spacing: 8) {
                        HStack {
                            Text("默认音量").font(.callout)
                            Spacer()
                            Slider(value: $playbackVolume).tint(.orange).frame(width: 140)
                            Text("\(Int(playbackVolume * 100))%").font(.caption).foregroundStyle(.secondary).frame(width: 32)
                        }
                        Divider()
                        HStack {
                            Text("默认倍速").font(.callout)
                            Spacer()
                            Picker("", selection: $playbackRate) {
                                ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { r in
                                    Text(String(format: "%.1fx", r)).tag(r)
                                }
                            }.pickerStyle(.segmented).frame(width: 300)
                        .onChange(of: playbackRate) { _, r in playerViewModel.setRate(Float(r)) }
                        }
                    }.padding(8)
                }

                // 字幕
                GroupBox("字幕") {
                    VStack(spacing: 8) {
                        HStack {
                            Text("API Key").font(.callout)
                            Spacer()
                            SecureField("opensubtitles.com", text: $apiKey).textFieldStyle(.roundedBorder).frame(width: 280)
                        }
                        Divider()
                        HStack {
                            Text("默认语言").font(.callout)
                            Spacer()
                            Picker("", selection: $defaultLanguage) {
                                Text("中文").tag("zh")
                                Text("英文").tag("en")
                                Text("双语").tag("zh,en")
                            }.pickerStyle(.segmented).frame(width: 220)
                        }
                    }.padding(8)
                }

                // 历史
                GroupBox("历史记录") {
                    VStack(spacing: 8) {
                        HStack {
                            Text("进度保存间隔").font(.callout)
                            Spacer()
                            Slider(value: $autoSaveInterval, in: 3...30, step: 1).tint(.orange).frame(width: 140)
                            Text("\(Int(autoSaveInterval))s").font(.caption).foregroundStyle(.secondary).frame(width: 28)
                        }
                        Divider()
                        HStack {
                            Text("最大条数").font(.callout)
                            Spacer()
                            Stepper("\(maxHistoryCount)", value: $maxHistoryCount, in: 20...500, step: 20)
                        }
                        Divider()
                        Button(role: .destructive) { clearHistory = true } label: {
                            Label("清空播放历史", systemImage: "trash").frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(.plain)
                        .confirmationDialog("确定清空全部播放历史？", isPresented: $clearHistory) {
                            Button("清空", role: .destructive) { UserDefaults.standard.removeObject(forKey: "history_data") }
                            Button("取消", role: .cancel) {}
                        }
                        Divider()
                        Button { clearCache = true } label: {
                            Label("清空首页缓存", systemImage: "xmark.bin").frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(.plain)
                        .confirmationDialog("确定清空首页缓存？", isPresented: $clearCache) {
                            Button("清空", role: .destructive) {
                                UserDefaults.standard.removeObject(forKey: "home_categories_cache")
                            }
                            Button("取消", role: .cancel) {}
                        }
                    }.padding(8)
                }

                // 关于
                GroupBox("关于") {
                    VStack(spacing: 4) {
                        HStack { Text("版本").foregroundStyle(.secondary); Spacer(); Text("1.0") }
                        HStack { Text("平台").foregroundStyle(.secondary); Spacer(); Text("macOS 14+") }
                        HStack { Text("数据来源").foregroundStyle(.secondary); Spacer(); Text("TVBox 公开API") }
                    }.padding(8)
                }
            }
            .padding()
            .frame(maxWidth: 520)
        }
        .navigationTitle("设置")
    }
}
