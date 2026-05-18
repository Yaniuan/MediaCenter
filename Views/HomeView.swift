import SwiftUI

struct HomeView: View {
    @Environment(SourceManager.self) private var sourceManager
    @Environment(HomeViewModel.self) private var viewModel

    var body: some View {
        ScrollView(.vertical) {
            if !sourceManager.isReady {
                loadingView(title: "正在连接数据源...", detail: sourceManager.loadStatus)
            } else if viewModel.isLoading && viewModel.categories.isEmpty {
                loadingView(title: "正在加载影视数据...", detail: "\(sourceManager.providers.count) 个源并发请求中")
            } else if let error = viewModel.errorMessage {
                errorView(error: error)
            } else if viewModel.categories.isEmpty {
                emptyView
            } else {
                categoryList
            }
        }
        .task {
            while !sourceManager.isReady {
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
            await viewModel.loadHomeData(providers: sourceManager.providers)
        }
        .onChange(of: sourceManager.isReady) { _, ready in
            if ready && viewModel.categories.isEmpty {
                Task { await viewModel.loadHomeData(providers: sourceManager.providers) }
            }
        }
    }

    private func loadingView(title: String, detail: String) -> some View {
        VStack(spacing: 16) {
            ProgressView().scaleEffect(1.5)
            Text(title).foregroundStyle(.secondary)
            Text(detail).font(.caption).foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 400)
    }

    private func errorView(error: String) -> some View {
        VStack(spacing: 16) {
            ContentUnavailableView("加载失败", systemImage: "wifi.slash", description: Text(error))
            HStack(spacing: 20) {
                Button("重试") {
                    Task { await viewModel.loadHomeData(providers: sourceManager.providers) }
                }
                .buttonStyle(.borderedProminent).tint(.orange)
            }
            Text("成功: \(viewModel.successCount) 源, 失败: \(viewModel.failCount) 源")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 400)
    }

    private var emptyView: some View {
        VStack(spacing: 16) {
            ContentUnavailableView(
                "暂无内容", systemImage: "film.stack",
                description: Text("源已连接但未返回数据，点重试再试试")
            )
            Button("重试") {
                Task { await viewModel.loadHomeData(providers: sourceManager.providers) }
            }
            .buttonStyle(.borderedProminent).tint(.orange)
        }
        .frame(maxWidth: .infinity, minHeight: 400)
    }

    private var categoryList: some View {
        LazyVStack(alignment: .leading, spacing: 24) {
            HStack {
                Text("\(viewModel.categories.count) 个分类")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Text("\(viewModel.successCount) 源").font(.caption).foregroundStyle(.green)
            }
            .padding(.horizontal)

            ForEach(viewModel.categories) { category in
                CategoryRowView(category: category)
            }
        }
        .padding(.top, 8)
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
        .padding(.horizontal)
    }
}
