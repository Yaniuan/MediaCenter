import SwiftUI

struct FavoritesView: View {
    @Environment(FavoritesViewModel.self) private var viewModel
    @Environment(\.navigateToDetail) private var navigateToDetail

    var body: some View {
        Group {
            if viewModel.favorites.isEmpty {
                ContentUnavailableView(
                    "暂无收藏",
                    systemImage: "heart",
                    description: Text("在影片详情页点击收藏按钮添加")
                )
            } else {
                List {
                    ForEach(viewModel.favorites, id: \.mediaId) { favorite in
                        let item = MediaItem(id: favorite.mediaId, name: favorite.name, cover: favorite.cover,
                                             year: nil, area: nil, type: favorite.type,
                                             sourceKey: favorite.sourceKey, remarks: nil)
                        Button { navigateToDetail(item) } label: {
                            HStack {
                                AsyncImage(url: URL(string: favorite.cover)) { phase in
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
                                    Text(favorite.name).font(.body)
                                    if let type = favorite.type {
                                        Text(type).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                viewModel.removeFavorite(favorite)
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("收藏")
        .onAppear { viewModel.loadAll() }
    }
}
