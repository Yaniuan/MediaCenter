import SwiftUI

struct HistoryView: View {
    @Environment(FavoritesViewModel.self) private var viewModel
    @Environment(\.navigateToDetail) private var navigateToDetail
    @Environment(PlayerViewModel.self) private var playerViewModel
    @Environment(SourceManager.self) private var sourceManager

    var body: some View {
        Group {
            if viewModel.history.isEmpty {
                ContentUnavailableView(
                    "暂无播放历史",
                    systemImage: "clock",
                    description: Text("开始播放影片后自动记录")
                )
            } else {
                List {
                    ForEach(viewModel.history, id: \.id) { entry in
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
                    .onDelete { indexSet in
                        for i in indexSet.sorted(by: >) {
                            viewModel.removeHistoryEntry(viewModel.history[i])
                        }
                    }
                }
            }
        }
        .navigationTitle("播放历史")
        .toolbar {
            if !viewModel.history.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button(role: .destructive) {
                        viewModel.clearHistory()
                    } label: {
                        Label("清空", systemImage: "trash")
                    }
                }
            }
        }
        .onAppear { viewModel.loadAll() }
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

        // Use the preferred (last successful) source if available
        let preferredKey = viewModel.getPreferredSource(mediaId: entry.mediaId) ?? entry.sourceKey
        let episode = Episode(name: entry.episodeName, url: entry.episodeUrl)
        let source = PlaySource(name: "", sourceKey: preferredKey, episodes: [episode])
        let item = MediaItem(id: entry.mediaId, name: entry.name, cover: entry.cover,
                             year: nil, area: nil, type: nil,
                             sourceKey: preferredKey, remarks: nil)
        playerViewModel.pendingSeek = entry.currentTime

        // Load sources from multiple providers for auto-switch support
        Task {
            var allSrcs: [PlaySource] = []
            var triedKeys = Set<String>()
            // Skip the current source's key (it's the one we're about to try)
            triedKeys.insert(preferredKey)

            for provider in sourceManager.providers where provider.isHealthy && allSrcs.count < 10 {
                // Try by ID first
                if let detail = try? await provider.getDetail(id: entry.mediaId), !detail.sources.isEmpty {
                    for src in detail.sources {
                        let key = src.sourceKey ?? ""
                        if !triedKeys.contains(key) {
                            allSrcs.append(src)
                            triedKeys.insert(key)
                        }
                    }
                    AppLogger.log("Preloaded \(detail.sources.count) from \(provider.sourceName) (total: \(allSrcs.count))")
                    continue
                }
                // Fallback: search by name
                if let results = try? await provider.search(keyword: entry.name, page: 1),
                   let match = results.first(where: { $0.name == entry.name }) ?? results.first,
                   let detail = try? await provider.getDetail(id: match.id), !detail.sources.isEmpty {
                    for src in detail.sources {
                        let key = src.sourceKey ?? ""
                        if !triedKeys.contains(key) {
                            allSrcs.append(src)
                            triedKeys.insert(key)
                        }
                    }
                    AppLogger.log("Preloaded \(detail.sources.count) from \(provider.sourceName) by name (total: \(allSrcs.count))")
                }
            }
            await MainActor.run {
                playerViewModel.play(item: item, source: source, episode: episode, url: entry.episodeUrl, allSources: allSrcs)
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
