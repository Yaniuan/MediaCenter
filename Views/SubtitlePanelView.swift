import SwiftUI
import AppKit

struct SubtitlePanelView: View {
    @Bindable var subtitleViewModel: SubtitleViewModel
    @State private var subtitleURLInput = ""
    @State private var onlineSearchText = ""

    enum SubtitleTab: String, CaseIterable {
        case current = "当前"
        case online = "在线"
        case local = "本地"
    }
    @State private var selectedTab: SubtitleTab = .current

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("字幕设置").font(.headline)
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Picker("来源", selection: $selectedTab) {
                ForEach(SubtitleTab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)

            switch selectedTab {
            case .current: currentSubtitlesView
            case .online: onlineSubtitlesView
            case .local: localSubtitlesView
            }

            Divider()

            if !subtitleViewModel.cues.isEmpty {
                Text("已加载: \(subtitleViewModel.loadedFileName ?? "未知") (\(subtitleViewModel.cues.count) 条)")
                    .font(.caption).foregroundStyle(.orange)
            }

            styleControls
            Spacer()
        }
        .padding()
        .frame(width: 420, height: 520)
        .onAppear {
            onlineSearchText = subtitleViewModel.mediaName
        }
    }

    // MARK: - Current Subtitle

    private var currentSubtitlesView: some View {
        Group {
            Toggle("显示字幕", isOn: $subtitleViewModel.isEnabled)
            if subtitleViewModel.cues.isEmpty {
                ContentUnavailableView(
                    "暂无字幕",
                    systemImage: "captions.bubble",
                    description: Text("在线搜索或手动加载 .srt 字幕文件")
                )
                .frame(height: 120)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(subtitleViewModel.loadedFileName ?? "")
                        .font(.callout).foregroundStyle(.primary)
                    Text("\(subtitleViewModel.cues.count) 条字幕")
                        .font(.caption).foregroundStyle(.secondary)

                    // Preview of first few cues
                    ScrollView {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(subtitleViewModel.cues.prefix(5)) { cue in
                                HStack {
                                    Text(formatTime(cue.startTime))
                                        .font(.caption2).foregroundStyle(.tertiary)
                                        .frame(width: 60, alignment: .trailing)
                                    Text(cue.text)
                                        .font(.caption).lineLimit(1)
                                }
                            }
                        }
                    }
                    .frame(height: 80)

                    Button("清除字幕") {
                        subtitleViewModel.clearSubtitles()
                    }
                    .buttonStyle(.bordered).tint(.red).font(.caption)
                }
            }
        }
    }

    // MARK: - Online Search

    private var onlineSubtitlesView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("影片名", text: $onlineSearchText)
                    .textFieldStyle(.roundedBorder)
                Button("搜索") {
                    Task {
                        await subtitleViewModel.searchOnlineSubtitles(
                            name: onlineSearchText,
                            year: nil
                        )
                    }
                }
                .buttonStyle(.borderedProminent).tint(.orange)
                .disabled(onlineSearchText.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if subtitleViewModel.isSearchingOnline {
                HStack {
                    ProgressView().scaleEffect(0.7)
                    Text("搜索中...").font(.callout).foregroundStyle(.secondary)
                }
            } else if let error = subtitleViewModel.searchError {
                VStack(alignment: .leading, spacing: 4) {
                    Text(error).foregroundStyle(.red).font(.callout)
                    Text("需要 OpenSubtitles API Key（设置页配置）")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else if subtitleViewModel.onlineResults.isEmpty {
                Text("未找到字幕，换个关键词试试")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                Text("\(subtitleViewModel.onlineResults.count) 个结果")
                    .font(.caption).foregroundStyle(.secondary)

                List(subtitleViewModel.onlineResults) { entry in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(entry.fileName).font(.callout).lineLimit(1)
                            Text("下载:\(entry.downloadCount) 评分:\(String(format: "%.1f", entry.rating))")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("下载") {
                            Task {
                                await subtitleViewModel.downloadAndLoadSubtitle(entry)
                            }
                        }
                        .buttonStyle(.borderedProminent).tint(.orange)
                        .controlSize(.small)
                    }
                }
                .frame(height: 150)
            }
        }
    }

    // MARK: - Local File

    private var localSubtitlesView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("字幕文件路径 (.srt)", text: $subtitleURLInput)
                    .textFieldStyle(.roundedBorder)
                Button("浏览") {
                    openFilePicker()
                }
                .buttonStyle(.bordered)
            }

            if !subtitleURLInput.isEmpty {
                Button("加载") {
                    let url = URL(fileURLWithPath: subtitleURLInput)
                    try? subtitleViewModel.loadSubtitles(from: url)
                }
                .buttonStyle(.borderedProminent).tint(.orange)
            }

            Text("支持 .srt 格式（.ass/.ssa 仅显示文本，不支持特效）")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: - Style

    private var styleControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("字幕样式").font(.subheadline).fontWeight(.semibold)

            HStack {
                Text("字体大小").font(.callout)
                Slider(value: $subtitleViewModel.fontSize, in: 12...36, step: 2).frame(width: 150)
                Text("\(Int(subtitleViewModel.fontSize))").font(.callout).frame(width: 30)
            }

            HStack {
                Text("延迟").font(.callout)
                Button { subtitleViewModel.adjustDelay(by: -0.5) } label: {
                    Image(systemName: "minus.circle")
                }.buttonStyle(.plain)
                Text(String(format: "%+.1fs", subtitleViewModel.delay))
                    .font(.callout).frame(width: 50)
                Button { subtitleViewModel.adjustDelay(by: 0.5) } label: {
                    Image(systemName: "plus.circle")
                }.buttonStyle(.plain)
                Button("重置") { subtitleViewModel.resetDelay() }
                    .buttonStyle(.plain).font(.caption).foregroundStyle(.orange)
            }

            Picker("位置", selection: $subtitleViewModel.position) {
                ForEach(SubtitlePosition.allCases, id: \.self) { pos in
                    Text(pos.rawValue).tag(pos)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    // MARK: - Helpers

    private func openFilePicker() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init(filenameExtension: "srt") ?? .plainText,
                                      .init(filenameExtension: "ass") ?? .plainText,
                                      .init(filenameExtension: "ssa") ?? .plainText,
                                      .plainText]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        if panel.runModal() == .OK, let url = panel.url {
            subtitleURLInput = url.path
            try? subtitleViewModel.loadSubtitles(from: url)
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        let h = Int(seconds) / 3600
        let m = (Int(seconds) % 3600) / 60
        let s = Int(seconds) % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }
}
