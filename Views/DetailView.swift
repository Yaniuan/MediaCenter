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
                    // Progress hint
                    if let progress = favoritesViewModel.getProgress(mediaId: item.id),
                       progress.totalTime > 0 {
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
                        EpisodeListView(
                            source: detail.sources[selectedSourceIndex],
                            item: item,
                            provider: sourceManager.providers.find(by: item.sourceKey)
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

                            // Record history
                            favoritesViewModel.addHistory(
                                mediaId: item.id,
                                name: item.name,
                                cover: item.cover,
                                episodeName: episode.name,
                                episodeUrl: resolvedURL,
                                sourceKey: item.sourceKey
                            )

                            playerViewModel.play(item: item, source: source, episode: episode, url: resolvedURL)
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
