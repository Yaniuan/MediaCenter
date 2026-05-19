import SwiftUI

struct DetailView: View {
    let item: MediaItem

    @Environment(PlayerViewModel.self) private var playerViewModel
    @Environment(DetailViewModel.self) private var detailViewModel
    @Environment(SourceManager.self) private var sourceManager
    @Environment(FavoritesViewModel.self) private var favoritesViewModel

    @State private var selectedSourceIndex = 0
    @State private var isFavorite = false

    var body: some View {
        ScrollView {
            if let detail = detailViewModel.detail {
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
                            Text(detail.name)
                                .font(.title).fontWeight(.bold)
                            if let year = detail.year {
                                Text(year).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Text(detail.description)
                                .font(.body).foregroundStyle(.secondary).lineLimit(6)
                        }
                    }

                    Divider()

                    if !detail.sources.isEmpty {
                        Picker("播放线路", selection: $selectedSourceIndex) {
                            ForEach(Array(detail.sources.enumerated()), id: \.offset) { index, source in
                                Text(source.name).tag(index)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    if selectedSourceIndex < detail.sources.count {
                        let selectedSource = detail.sources[selectedSourceIndex]
                        EpisodeListView(
                            source: selectedSource,
                            item: item,
                            provider: sourceManager.providers.find(by: selectedSource.sourceKey ?? item.sourceKey),
                            allSources: detail.sources
                        )
                    }
                }
                .padding()
            } else if detailViewModel.isLoading {
                ProgressView("加载详情...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = detailViewModel.errorMessage {
                ContentUnavailableView("加载失败", systemImage: "exclamationmark.triangle", description: Text(error))
            }
        }
        .task {
            await detailViewModel.loadDetail(
                id: item.id,
                sourceKey: item.sourceKey,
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
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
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
                        .foregroundStyle(isFavorite ? .red : .secondary)
                }
                .help(isFavorite ? "取消收藏" : "添加收藏")
            }
        }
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
            let preferredKey = favoritesViewModel.getPreferredSource(mediaId: item.id) ?? historyEntry.sourceKey
            let episode = Episode(name: historyEntry.episodeName, url: historyEntry.episodeUrl)
            let source = PlaySource(name: "", sourceKey: preferredKey, episodes: [episode])
            let allSrcs = detailViewModel.detail?.sources ?? []
            playerViewModel.pendingSeek = progress.currentTime
            playerViewModel.play(item: item, source: source, episode: episode, url: historyEntry.episodeUrl, allSources: allSrcs)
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
                let allSrcs = detailViewModel.detail?.sources ?? []
                await MainActor.run {
                    playerViewModel.pendingSeek = progress.currentTime
                    playerViewModel.play(item: item, source: firstSource, episode: firstEpisode, url: url, allSources: allSrcs)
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
                        Task {
                            let resolvedURL: String
                            if let provider = provider {
                                do {
                                    resolvedURL = try await provider.getPlayUrl(episode: episode)
                                } catch {
                                    resolvedURL = episode.url
                                }
                            } else {
                                resolvedURL = episode.url
                            }

                            let progress = favoritesViewModel.getProgress(mediaId: item.id)
                            favoritesViewModel.addHistory(
                                mediaId: item.id,
                                name: item.name,
                                cover: item.cover,
                                episodeName: episode.name,
                                episodeUrl: resolvedURL,
                                sourceKey: item.sourceKey,
                                currentTime: progress?.currentTime ?? 0,
                                totalTime: progress?.totalTime ?? 0
                            )

                            AppLogger.log("Playing URL: \(resolvedURL.prefix(150))")
                            playerViewModel.play(item: item, source: source, episode: episode, url: resolvedURL, allSources: allSources)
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
