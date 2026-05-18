import SwiftUI

struct HomeView: View {
    @Environment(SourceManager.self) private var sourceManager
    @Environment(HomeViewModel.self) private var viewModel

    var body: some View {
        ScrollView(.vertical) {
            if viewModel.isLoading && viewModel.categories.isEmpty {
                VStack(spacing: 16) {
                    ProgressView().scaleEffect(1.5)
                    Text("正在加载影视数据...").foregroundStyle(.secondary)
                    Text("首次加载可能需要较长时间").font(.caption).foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, minHeight: 400)
            } else if let error = viewModel.errorMessage {
                VStack(spacing: 16) {
                    ContentUnavailableView(
                        "加载失败",
                        systemImage: "wifi.slash",
                        description: Text(error)
                    )
                    Button("重试") {
                        Task { await viewModel.loadHomeData(providers: sourceManager.providers) }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                }
                .frame(maxWidth: .infinity, minHeight: 400)
            } else if viewModel.categories.isEmpty {
                VStack(spacing: 16) {
                    ContentUnavailableView(
                        "暂无内容",
                        systemImage: "antenna.radiowaves.left.and.right",
                        description: Text("前往「源管理」添加影视数据源后即可浏览内容")
                    )
                    Button("前往源管理") {
                        // Switch to sources tab via notification or direct action
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                }
                .frame(maxWidth: .infinity, minHeight: 400)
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
            if viewModel.categories.isEmpty {
                await viewModel.loadHomeData(providers: sourceManager.providers)
            }
        }
    }
}

struct CategoryRowView: View {
    let category: Category

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(category.name)
                .font(.title2).fontWeight(.semibold).foregroundStyle(.primary)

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
