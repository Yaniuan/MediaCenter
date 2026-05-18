import SwiftUI

struct HomeView: View {
    @Environment(SourceManager.self) private var sourceManager
    @Environment(HomeViewModel.self) private var viewModel

    var body: some View {
        ScrollView(.vertical) {
            if viewModel.isLoading && viewModel.categories.isEmpty {
                VStack {
                    ProgressView()
                        .scaleEffect(1.5)
                    Text("加载中...")
                        .foregroundStyle(.secondary)
                        .padding(.top)
                }
                .frame(maxWidth: .infinity, minHeight: 400)
            } else if let error = viewModel.errorMessage {
                ContentUnavailableView(
                    "加载失败",
                    systemImage: "wifi.slash",
                    description: Text(error)
                )
            } else {
                LazyVStack(alignment: .leading, spacing: 24) {
                    ForEach(viewModel.categories) { category in
                        CategoryRowView(category: category)
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)
            }
        }
        .task {
            await viewModel.loadHomeData(providers: sourceManager.providers)
        }
        .refreshable {
            await viewModel.loadHomeData(providers: sourceManager.providers)
        }
    }
}

struct CategoryRowView: View {
    let category: Category

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(category.name)
                .font(.title2)
                .fontWeight(.semibold)
                .foregroundStyle(.primary)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(category.items) { item in
                        NavigationLink(value: item) {
                            MediaCardView(item: item)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}
