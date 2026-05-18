import SwiftUI

struct HistoryView: View {
    @Environment(FavoritesViewModel.self) private var viewModel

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
                    ForEach(viewModel.history, id: \.mediaId) { entry in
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
                            VStack(alignment: .leading) {
                                Text(entry.name).font(.body)
                                Text(entry.episodeName).font(.caption).foregroundStyle(.secondary)
                                Text(entry.playedAt, style: .relative).font(.caption2).foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("播放历史")
        .onAppear { viewModel.loadAll() }
    }
}
