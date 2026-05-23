import SwiftUI

struct DetailView: View {
    let item: MediaItem

    @Environment(PlayerViewModel.self) private var playerViewModel
    @Environment(DetailViewModel.self) private var detailViewModel
    @Environment(SourceManager.self) private var sourceManager
    @Environment(FavoritesViewModel.self) private var favoritesViewModel

    @State private var selectedSourceIndex = 0
    @State private var isFavorite = false

    private var isBrowserSource: Bool {
        PlayerViewModel.browserPlaybackSourceKeys.contains(item.sourceKey)
    }

    var body: some View {
        ZStack {
            if let detail = detailViewModel.detail {
                ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Progress hint with resume button
                    if let progress = favoritesViewModel.getProgress(mediaId: item.id),
                       progress.totalTime > 0 {
                        HStack(spacing: 8) {
                            HStack(spacing: 4) {
                                Image(systemName: "play.rectangle")
                                    .foregroundStyle(.orange)
                                Text("上次观看到 ")
                                    .font(.caption).foregroundStyle(.secondary)
                                Text(formatTime(progress.currentTime))
                                    .font(.caption).fontWeight(.medium).foregroundStyle(.orange)
                                Text(" / \(formatTime(progress.totalTime))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                resumeFromHistory(progress: progress)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "play.fill")
                                    Text("继续播放")
                                }
                                .font(.caption).fontWeight(.medium)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(.orange)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(.regularMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }

                    HStack(alignment: .top, spacing: 20) {
                        AsyncImage(url: URL(string: detail.cover)) { phase in
                            if let image = phase.image {
                                image.resizable()
                                    .aspectRatio(2/3, contentMode: .fill)
                                    .frame(width: 160, height: 240)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            } else {
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(.quaternary)
                                    .frame(width: 160, height: 240)
                            }
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(detail.name)
                                    .font(.title).fontWeight(.bold)
                                Spacer()
                                Button {
                                    if isFavorite {
                                        if let fav = favoritesViewModel.favorites.first(where: { $0.mediaId == item.id }) {
                                            favoritesViewModel.removeFavorite(fav)
                                        }
                                    } else {
                                        favoritesViewModel.addFavorite(item)
                                    }
                                    isFavorite.toggle()
                                } label: {
                                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                                        .font(.title2)
                                        .foregroundStyle(isFavorite ? .red : .secondary)
                                }
                                .buttonStyle(.plain)
                                .help(isFavorite ? "取消收藏" : "添加收藏")
                            }
                            if isBrowserSource {
                                HStack(spacing: 6) {
                                    Image(systemName: "globe")
                                    Text("网页源")
                                }
                                .font(.caption).fontWeight(.medium)
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.orange.opacity(0.12))
                                .clipShape(Capsule())
                            }
                            if let year = detail.year {
                                Text(year).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Text(detail.description)
                                .font(.body).foregroundStyle(.secondary).lineLimit(6)
                        }
                    }

                    Divider()

                    MergedEpisodeListView(
                        sources: detail.sources,
                        item: item,
                        sourceManager: sourceManager
                    )
                }
                .padding()
                .padding()
                }
            }
            if detailViewModel.detail == nil, detailViewModel.isLoading {
                ProgressView("加载详情...")
            } else if detailViewModel.detail == nil, let error = detailViewModel.errorMessage {
                ContentUnavailableView("加载失败", systemImage: "exclamationmark.triangle", description: Text(error))
            }
        }
        .task(id: item.id) {
            guard !item.id.isEmpty else { return }
            // Update favorite status when item changes
            isFavorite = favoritesViewModel.favorites.contains { $0.mediaId == item.id }
            await detailViewModel.loadDetail(
                id: item.id,
                sourceKey: item.sourceKey,
                showName: item.name,
                from: sourceManager.providers
            )
        }
        .onAppear {
            isFavorite = favoritesViewModel.favorites.contains { $0.mediaId == item.id }
        }
        .onChange(of: detailViewModel.detail?.sources.count ?? 0) { _, _ in
            autoSelectLastWatchedSource()
        }
        .navigationTitle(item.name)
    }

    private func autoSelectLastWatchedSource() {
        guard let sources = detailViewModel.detail?.sources, !sources.isEmpty else { return }
        // 1. Prefer the last successful source
        if let preferredKey = favoritesViewModel.getPreferredSource(mediaId: item.id),
           let srcIdx = sources.firstIndex(where: { $0.sourceKey == preferredKey }) {
            selectedSourceIndex = srcIdx
            return
        }
        // 2. Fallback to source from history
        if let historyEntry = favoritesViewModel.history.first(where: { $0.mediaId == item.id }),
           let srcIdx = sources.firstIndex(where: { $0.sourceKey == historyEntry.sourceKey }) {
            selectedSourceIndex = srcIdx
        }
    }

    private func resumeFromHistory(progress: ProgressEntry) {
        // Find the history entry for this show to get episode info
        if let historyEntry = favoritesViewModel.history.first(where: { $0.mediaId == item.id }) {
            let epNum = Int(historyEntry.episodeName.compactMap { $0.isNumber ? String($0) : nil }.joined()) ?? 0
            let preferredKey = favoritesViewModel.getPreferredSource(mediaId: item.id, episodeNumber: epNum) ?? historyEntry.sourceKey
            let episode = Episode(name: historyEntry.episodeName, url: historyEntry.episodeUrl)
            let source = PlaySource(name: "", sourceKey: preferredKey, episodes: [episode])
            let allSrcs = detailViewModel.detail?.sources ?? []
            Task {
                let provider = sourceManager.providers.find(by: preferredKey)
                let resolvedURL = (try? await provider?.getPlayUrl(episode: episode)) ?? historyEntry.episodeUrl
                let presentation = await PlayerViewModel.determinePlaybackPresentation(for: resolvedURL, provider: provider)
                await MainActor.run {
                    playerViewModel.pendingSeek = progress.currentTime
                    playerViewModel.play(
                        item: item,
                        source: source,
                        episode: episode,
                        url: resolvedURL,
                        allSources: allSrcs,
                        presentation: presentation
                    )
                }
            }
        } else {
            // Fallback: try any source's first episode
            guard let firstSource = detailViewModel.detail?.sources.first,
                  let firstEpisode = firstSource.episodes.first else { return }
            Task {
                let provider = sourceManager.providers.find(by: firstSource.sourceKey ?? item.sourceKey)
                let url: String
                if let p = provider {
                    url = (try? await p.getPlayUrl(episode: firstEpisode)) ?? firstEpisode.url
                } else {
                    url = firstEpisode.url
                }
                let presentation = await PlayerViewModel.determinePlaybackPresentation(for: url, provider: provider)
                let allSrcs = detailViewModel.detail?.sources ?? []
                await MainActor.run {
                    playerViewModel.pendingSeek = progress.currentTime
                    playerViewModel.play(
                        item: item,
                        source: firstSource,
                        episode: firstEpisode,
                        url: url,
                        allSources: allSrcs,
                        presentation: presentation
                    )
                }
            }
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        let h = Int(seconds) / 3600
        let m = (Int(seconds) % 3600) / 60
        let s = Int(seconds) % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }
}

// MARK: - Merged Episode List (all sources combined)

struct MergedEpisodeListView: View {
    let sources: [PlaySource]
    let item: MediaItem
    let sourceManager: SourceManager

    @Environment(PlayerViewModel.self) private var playerViewModel
    @Environment(FavoritesViewModel.self) private var favoritesViewModel

    /// Extract clean episode number from raw name, normalized to "第X集"
    func cleanName(_ raw: String) -> String {
        // Try to extract number from any pattern
        let patterns = [#"第\s*(\d+)\s*集"#, #"^\$(\d+)"#, #"EP(\d+)"#, #"#(\d+)"#, #"(\d+)"#]
        for pat in patterns {
            if let match = raw.range(of: pat, options: .regularExpression) {
                var numStr = String(raw[match])
                numStr = numStr.replacingOccurrences(of: #"[^0-9]"#, with: "", options: .regularExpression)
                if let n = Int(numStr) {
                    return "第\(n)集"
                }
            }
        }
        return raw
    }

    /// Merged unique episodes across all sources
    var mergedEpisodes: [(name: String, candidates: [(source: PlaySource, episode: Episode)])] {
        var map: [String: [(PlaySource, Episode)]] = [:]
        for src in sources {
            for ep in src.episodes {
                let clean = cleanName(ep.name)
                map[clean, default: []].append((src, ep))
            }
        }
        // Sort by numeric value
        let sorted = map.sorted { a, b in
            let na = Int(a.key.replacingOccurrences(of: #"[^0-9]"#, with: "", options: .regularExpression)) ?? 0
            let nb = Int(b.key.replacingOccurrences(of: #"[^0-9]"#, with: "", options: .regularExpression)) ?? 0
            return na < nb
        }
        return sorted.map { (name: $0.key, candidates: $0.value) }
    }

    var body: some View {
        if mergedEpisodes.isEmpty {
            Text("暂无剧集").font(.caption).foregroundStyle(.secondary)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                sourceSummary

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                    ForEach(mergedEpisodes, id: \.name) { item in
                        Button {
                            playWithFallback(name: item.name, candidates: item.candidates)
                        } label: {
                            Text(item.name)
                                .font(.caption)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(.regularMaterial)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var sourceSummary: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(sources.enumerated()), id: \.offset) { _, source in
                    HStack(spacing: 6) {
                        Text(source.name)
                            .font(.caption)
                            .lineLimit(1)
                        if isBrowserSource(source) {
                            Text("网页源")
                                .font(.caption2).fontWeight(.medium)
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.orange.opacity(0.12))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.regularMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }

    private func isBrowserSource(_ source: PlaySource) -> Bool {
        let key = source.sourceKey ?? item.sourceKey
        return PlayerViewModel.browserPlaybackSourceKeys.contains(key)
    }

    private func playWithFallback(name: String, candidates: [(source: PlaySource, episode: Episode)]) {
        guard let first = candidates.first else { return }
        let progress = favoritesViewModel.getProgress(mediaId: item.id)

        favoritesViewModel.addHistory(
            mediaId: item.id, name: item.name, cover: item.cover,
            episodeName: first.episode.name, episodeUrl: first.episode.url,
            sourceKey: item.sourceKey,
            currentTime: progress?.currentTime ?? 0, totalTime: progress?.totalTime ?? 0
        )

        Task {
            for (src, ep) in candidates {
                let key = src.sourceKey ?? ""
                guard let prov = sourceManager.providers.find(by: key) else { continue }
                if let resolved = try? await prov.getPlayUrl(episode: ep),
                   !resolved.isEmpty {
                    let presentation = await PlayerViewModel.determinePlaybackPresentation(for: resolved, provider: prov)
                    let reachable = await PlayerViewModel.isResolvedPlaybackTargetReachable(resolved, presentation: presentation)
                    guard reachable else { continue }
                    await MainActor.run {
                        playerViewModel.play(
                            item: item,
                            source: src,
                            episode: ep,
                            url: resolved,
                            allSources: sources,
                            presentation: presentation
                        )
                        AppLogger.log("playWithFallback: resolved playback target from \(src.name)")
                    }
                    return
                }
            }

            let fallbackKey = first.source.sourceKey ?? item.sourceKey
            let fallbackProvider = sourceManager.providers.find(by: fallbackKey)
            let fallbackPresentation = await PlayerViewModel.determinePlaybackPresentation(for: first.episode.url, provider: fallbackProvider)
            await MainActor.run {
                playerViewModel.play(
                    item: item,
                    source: first.source,
                    episode: first.episode,
                    url: first.episode.url,
                    allSources: sources,
                    presentation: fallbackPresentation
                )
            }
        }
    }
}

struct EpisodeListView: View {
    let source: PlaySource
    let item: MediaItem
    let provider: (any ResourceProvider)?
    let allSources: [PlaySource]

    @Environment(PlayerViewModel.self) private var playerViewModel
    @Environment(FavoritesViewModel.self) private var favoritesViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(source.name).font(.headline)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                ForEach(source.episodes) { episode in
                    Button {
                        let progress = favoritesViewModel.getProgress(mediaId: item.id)
                        favoritesViewModel.addHistory(
                            mediaId: item.id,
                            name: item.name,
                            cover: item.cover,
                            episodeName: episode.name,
                            episodeUrl: episode.url,
                            sourceKey: item.sourceKey,
                            currentTime: progress?.currentTime ?? 0,
                            totalTime: progress?.totalTime ?? 0
                        )
                        Task {
                            let resolved = (try? await provider?.getPlayUrl(episode: episode)) ?? episode.url
                            let presentation = await PlayerViewModel.determinePlaybackPresentation(for: resolved, provider: provider)
                            await MainActor.run {
                                playerViewModel.play(
                                    item: item,
                                    source: source,
                                    episode: episode,
                                    url: resolved,
                                    allSources: allSources,
                                    presentation: presentation
                                )
                            }
                        }
                    } label: {
                        Text(episode.name)
                            .font(.caption)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(.regularMaterial)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
