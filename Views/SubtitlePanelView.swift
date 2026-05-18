import SwiftUI

struct SubtitlePanelView: View {
    @Bindable var subtitleViewModel: SubtitleViewModel
    @State private var subtitleURLInput = ""

    enum SubtitleTab: String, CaseIterable {
        case embedded = "内嵌"
        case online = "在线"
        case local = "本地"
    }
    @State private var selectedTab: SubtitleTab = .embedded

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("字幕设置")
                .font(.headline)

            Picker("来源", selection: $selectedTab) {
                ForEach(SubtitleTab.allCases, id: \.self) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)

            switch selectedTab {
            case .embedded:
                embeddedSubtitlesView
            case .online:
                onlineSubtitlesView
            case .local:
                localSubtitlesView
            }

            Divider()

            // Subtitle style controls
            styleControls

            Spacer()
        }
        .padding()
        .frame(width: 400, height: 500)
    }

    // MARK: - Embedded Subtitles

    private var embeddedSubtitlesView: some View {
        Group {
            Toggle("启用字幕", isOn: $subtitleViewModel.isEnabled)

            if subtitleViewModel.isEnabled {
                if subtitleViewModel.availableTracks.isEmpty {
                    Text("未检测到内嵌字幕")
                        .foregroundStyle(.secondary)
                        .font(.callout)
                } else {
                    List(subtitleViewModel.availableTracks) { track in
                        HStack {
                            Text(track.name)
                            if let lang = track.language {
                                Text(lang).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if track == subtitleViewModel.activeTrack {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.orange)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            subtitleViewModel.activeTrack = track
                            subtitleViewModel.isEnabled = true
                        }
                    }
                }
            }
        }
    }

    // MARK: - Online Subtitles

    private var onlineSubtitlesView: some View {
        VStack(alignment: .leading, spacing: 8) {
            if subtitleViewModel.isSearchingOnline {
                ProgressView("搜索在线字幕...")
            } else if let error = subtitleViewModel.searchError {
                Text(error)
                    .foregroundStyle(.red)
                    .font(.callout)
            } else if subtitleViewModel.onlineResults.isEmpty {
                ContentUnavailableView(
                    "搜索在线字幕",
                    systemImage: "globe",
                    description: Text("输入影片名搜索 OpenSubtitles")
                )
            } else {
                List(subtitleViewModel.onlineResults) { entry in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(entry.fileName)
                                .font(.callout)
                            Text("下载: \(entry.downloadCount) | 评分: \(String(format: "%.1f", entry.rating))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("下载") {
                            Task {
                                _ = await subtitleViewModel.downloadSubtitle(entry)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                    }
                }
            }
        }
    }

    // MARK: - Local Subtitles

    private var localSubtitlesView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("字幕文件路径 (.srt/.ass/.ssa)", text: $subtitleURLInput)
                    .textFieldStyle(.roundedBorder)
                Button("加载") {
                    // Load local subtitle file
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
            }

            Text("支持 .srt, .ass, .ssa 格式")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Style Controls

    private var styleControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("字幕样式")
                .font(.subheadline)
                .fontWeight(.semibold)

            // Font size
            HStack {
                Text("字体大小")
                    .font(.callout)
                Slider(value: $subtitleViewModel.fontSize, in: 12...36, step: 2)
                    .frame(width: 150)
                Text("\(Int(subtitleViewModel.fontSize))")
                    .font(.callout)
                    .frame(width: 30)
            }

            // Delay
            HStack {
                Text("延迟")
                    .font(.callout)
                Button {
                    subtitleViewModel.adjustDelay(by: -0.5)
                } label: {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.plain)

                Text(String(format: "%+.1fs", subtitleViewModel.delay))
                    .font(.callout)
                    .frame(width: 50)

                Button {
                    subtitleViewModel.adjustDelay(by: 0.5)
                } label: {
                    Image(systemName: "plus.circle")
                }
                .buttonStyle(.plain)

                Button("重置") {
                    subtitleViewModel.resetDelay()
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundStyle(.orange)
            }

            // Position
            Picker("位置", selection: $subtitleViewModel.position) {
                ForEach(SubtitlePosition.allCases, id: \.self) { pos in
                    Text(pos.rawValue).tag(pos)
                }
            }
            .pickerStyle(.segmented)
        }
    }
}
