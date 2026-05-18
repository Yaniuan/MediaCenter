import SwiftUI

struct HomeView: View {
    @Environment(SourceManager.self) private var sourceManager
    @Environment(HomeViewModel.self) private var viewModel

    var body: some View {
        ScrollView(.vertical) {
            if !sourceManager.isReady {
                VStack(spacing: 16) {
                    ProgressView().scaleEffect(1.5)
                    Text("正在连接数据源...").foregroundStyle(.secondary)
                    if !sourceManager.loadStatus.isEmpty {
                        Text(sourceManager.loadStatus)
                            .font(.caption).foregroundStyle(.tertiary)
                    }
                    if let err = sourceManager.errorMessage {
                        Text(err).font(.caption).foregroundStyle(.red)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 400)
            } else if viewModel.isLoading && viewModel.categories.isEmpty {
                VStack(spacing: 16) {
                    ProgressView().scaleEffect(1.5)
                    Text("正在加载影视数据...").foregroundStyle(.secondary)
                    if !sourceManager.loadStatus.isEmpty {
                        Text(sourceManager.loadStatus).font(.caption).foregroundStyle(.tertiary)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 400)
            } else if let error = viewModel.errorMessage {
                VStack(spacing: 16) {
                    ContentUnavailableView("加载失败", systemImage: "wifi.slash", description: Text(error))
                    Button("重试") {
                        Task { await viewModel.loadHomeData(providers: sourceManager.providers) }
                    }
                    .buttonStyle(.borderedProminent).tint(.orange)
                }
                .frame(maxWidth: .infinity, minHeight: 400)
            } else if viewModel.categories.isEmpty {
                VStack(spacing: 16) {
                    ContentUnavailableView(
                        "暂无内容",
                        systemImage: "film.stack",
                        description: Text("源已连接但暂无分类数据")
                    )
                    Button("重试") {
                        Task { await viewModel.loadHomeData(providers: sourceManager.providers) }
                    }
                    .buttonStyle(.borderedProminent).tint(.orange)
                }
                .frame(maxWidth: .infinity, minHeight: 400)
            } else {
                LazyVStack(alignment: .leading, spacing: 24) {
                    ForEach(viewModel.categories) { category in
                        CategoryRowView(category: category)
                    }
                }
                .padding(.horizontal).padding(.top, 8)
            }
        }
        .task {
            // Wait for sources to be ready
            while !sourceManager.isReady {
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            await viewModel.loadHomeData(providers: sourceManager.providers)
        }
        .onChange(of: sourceManager.isReady) { _, ready in
            if ready && viewModel.categories.isEmpty {
                Task { await viewModel.loadHomeData(providers: sourceManager.providers) }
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
