import SwiftUI

struct HistoryView: View {
    @Environment(FavoritesViewModel.self) private var viewModel
    @Environment(\.navigateToDetail) private var navigateToDetail
    @Environment(PlayerViewModel.self) private var playerViewModel
    @Environment(SourceManager.self) private var sourceManager

    var body: some View {
        Group {
            if viewModel.history.isEmpty {
                VStack {
                    Spacer()
                    ContentUnavailableView(
                        "暂无播放历史",
                        systemImage: "clock",
                        description: Text("开始播放影片后自动记录")
                    )
                    Spacer()
                }
            } else {
                VStack(spacing: 0) {
                    // Clear button bar
                    HStack {
                        Spacer()
                        Text("共 \(viewModel.history.count) 条")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button(role: .destructive) {
                            viewModel.clearHistory()
                        } label: {
                            Label("清空记录", systemImage: "trash")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)

                    List {
                        ForEach(viewModel.history, id: \.id) { entry in
                            historyEntryView(entry: entry)
                        }
                        .onDelete { indexSet in
                            for i in indexSet.sorted(by: >) {
                                viewModel.removeHistoryEntry(viewModel.history[i])
                            }
                        }
                    }
                    .listStyle(.inset)
                    .scrollContentBackground(.hidden)
                }
            }
        }
        .onAppear { viewModel.loadAll() }
    }

    // MARK: - History Entry

    @ViewBuilder
    private func historyEntryView(entry: HistoryEntry) -> some View {
        let item = MediaItem(id: entry.mediaId, name: entry.name, cover: entry.cover,
                             year: nil, area: nil, type: nil,
                             sourceKey: entry.sourceKey, remarks: nil)
        VStack(spacing: 0) {
            Button { navigateToDetail(item) } label: {
                historyRow(entry: entry)
            }
            .buttonStyle(.plain)

            // Progress bar
            if entry.currentTime > 0, entry.totalTime > 0 {
                let pct = min(entry.currentTime / entry.totalTime, 1.0)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Rectangle()
                            .fill(.quaternary)
                            .frame(height: 3)
                        Rectangle()
                            .fill(.orange)
                            .frame(width: geo.size.width * CGFloat(pct), height: 3)
                    }
                }
                .frame(height: 3)
                .padding(.leading, 76)
                .padding(.trailing, 8)
            }
        }
        .contextMenu {
            if entry.currentTime > 0 {
                Button {
                    resumePlayback(entry: entry)
                } label: {
                    Label("继续播放", systemImage: "play.fill")
                }
            }
            Button(role: .destructive) {
                viewModel.removeHistoryEntry(entry)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    // MARK: - Row

    @ViewBuilder
    private func historyRow(entry: HistoryEntry) -> some View {
        HStack {
            AsyncImage(url: URL(string: entry.cover)) { phase in
                if let image = phase.image {
                    image.resizable()
                        .aspectRatio(2/3, contentMode: .fill)
                        .frame(width: 60, height: 90)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                } else {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(.quaternary)
                        .frame(width: 60, height: 90)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.name).font(.body).lineLimit(1)
                Text(entry.episodeName).font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Text(formatRelativeTime(entry.playedAt)).font(.caption2).foregroundStyle(.tertiary)
                    if entry.currentTime > 0 {
                        Text("· 看到 \(formatTime(entry.currentTime))")
                            .font(.caption2).foregroundStyle(.orange)
                    }
                }
            }
            Spacer()
            // Resume button
            if entry.currentTime > 0 {
                Button {
                    resumePlayback(entry: entry)
                } label: {
                    Image(systemName: "play.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.orange)
                }
                .buttonStyle(.plain)
                .help("从 \(formatTime(entry.currentTime)) 继续播放")
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Resume

    private func resumePlayback(entry: HistoryEntry) {
        AppLogger.log("Resume playback: \(entry.name) \(entry.episodeName) at \(entry.currentTime)s")

        let epNum = Int(entry.episodeName.compactMap { $0.isNumber ? String($0) : nil }.joined()) ?? 0
        let preferredKey = viewModel.getPreferredSource(mediaId: entry.mediaId, episodeNumber: epNum) ?? entry.sourceKey
        let episode = Episode(name: entry.episodeName, url: entry.episodeUrl)
        let source = PlaySource(name: "", sourceKey: preferredKey, episodes: [episode])
        let item = MediaItem(id: entry.mediaId, name: entry.name, cover: entry.cover,
                             year: nil, area: nil, type: nil,
                             sourceKey: preferredKey, remarks: nil)
        Task {
            let provider = sourceManager.providers.find(by: preferredKey)
            let resolvedURL = (try? await provider?.getPlayUrl(episode: episode)) ?? entry.episodeUrl
            let presentation = await PlayerViewModel.determinePlaybackPresentation(for: resolvedURL, provider: provider)
            await MainActor.run {
                playerViewModel.pendingSeek = entry.currentTime
                playerViewModel.play(
                    item: item,
                    source: source,
                    episode: episode,
                    url: resolvedURL,
                    presentation: presentation
                )
            }
        }

        Task {
            var allSrcs: [PlaySource] = []
            var triedKeys = Set<String>()
            triedKeys.insert(preferredKey)

            for provider in sourceManager.providers where provider.isHealthy && allSrcs.count < 10 {
                if let detail = try? await provider.getDetail(id: entry.mediaId), !detail.sources.isEmpty {
                    for src in detail.sources {
                        let key = src.sourceKey ?? ""
                        if !triedKeys.contains(key) { allSrcs.append(src); triedKeys.insert(key) }
                    }
                    continue
                }
                if let results = try? await provider.search(keyword: entry.name, page: 1),
                   let match = results.first(where: { $0.name == entry.name }) ?? results.first,
                   let detail = try? await provider.getDetail(id: match.id), !detail.sources.isEmpty {
                    for src in detail.sources {
                        let key = src.sourceKey ?? ""
                        if !triedKeys.contains(key) { allSrcs.append(src); triedKeys.insert(key) }
                    }
                }
            }
            await MainActor.run {
                if !allSrcs.isEmpty {
                    playerViewModel.allSources = allSrcs
                    AppLogger.log("Background loaded \(allSrcs.count) backup sources")
                }
            }
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        let h = Int(seconds) / 3600
        let m = (Int(seconds) % 3600) / 60
        let s = Int(seconds) % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }

    private func formatRelativeTime(_ date: Date) -> String {
        let interval = Date().timeIntervalSince(date)
        if interval < 60 { return "刚刚" }
        if interval < 3600 { return "\(Int(interval / 60)) 分钟前" }
        if interval < 86400 { return "\(Int(interval / 3600)) 小时前" }
        if interval < 604800 { return "\(Int(interval / 86400)) 天前" }
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd"
        return formatter.string(from: date)
    }
}
