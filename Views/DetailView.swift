import SwiftUI

struct DetailView: View {
    let item: MediaItem

    @Environment(PlayerViewModel.self) private var playerViewModel
    @Environment(DetailViewModel.self) private var detailViewModel
    @Environment(SourceManager.self) private var sourceManager

    @State private var selectedSourceIndex = 0

    var body: some View {
        ScrollView {
            if let detail = detailViewModel.detail {
                VStack(alignment: .leading, spacing: 16) {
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
        .navigationTitle(item.name)
    }
}

struct EpisodeListView: View {
    let source: PlaySource
    let item: MediaItem
    let provider: (any ResourceProvider)?

    @Environment(PlayerViewModel.self) private var playerViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(source.name).font(.headline)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                ForEach(source.episodes) { episode in
                    Button {
                        Task {
                            if let provider = provider {
                                do {
                                    let url = try await provider.getPlayUrl(episode: episode)
                                    playerViewModel.play(item: item, source: source, episode: episode, url: url)
                                } catch {
                                    playerViewModel.play(item: item, source: source, episode: episode, url: episode.url)
                                }
                            } else {
                                playerViewModel.play(item: item, source: source, episode: episode, url: episode.url)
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
