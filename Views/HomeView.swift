import SwiftUI

struct HomeView: View {
    @Environment(SourceManager.self) private var sourceManager
    @Environment(\.navigateToDetail) private var navigateToDetail
    @Environment(HomeViewModel.self) private var viewModel
    @Environment(SearchViewModel.self) private var searchViewModel
    @Environment(FavoritesViewModel.self) private var favoritesVM
    @State private var hasTriggeredLoad = false
    @State private var selectedCategory: Category?
    @AppStorage("lastHomeCategory") private var lastCategory: String = ""
    @AppStorage("pendingSearchQuery") private var pendingSearchQuery = ""
    @State private var searchText = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if !sourceManager.isReady {
                loadingView(title: "正在连接数据源...", detail: sourceManager.loadStatus)
            } else if viewModel.isLoading && viewModel.categories.isEmpty {
                loadingView(title: "正在加载影视数据...", detail: "\(sourceManager.providers.count) 个源并发请求中")
            } else if viewModel.categories.isEmpty, let error = viewModel.errorMessage {
                errorView(error: error)
            } else if viewModel.categories.isEmpty {
                emptyView
            } else {
                // Search bar at top
                searchBar

                // Category tabs (hidden during search)
                if searchText.isEmpty { categoryTabs }

                if searchText.isEmpty { Divider() }

                // Content
                if !searchText.isEmpty {
                    searchResults
                } else if let cat = selectedCategory {
                    categoryContent(cat)
                } else {
                    allCategoriesGrid
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: sourceManager.isReady) {
            guard sourceManager.isReady, !hasTriggeredLoad else { return }
            hasTriggeredLoad = true
            if viewModel.categories.isEmpty {
                await viewModel.loadHomeData(providers: sourceManager.providers)
            }
        }
        .onAppear {
            if !lastCategory.isEmpty, let cat = viewModel.categories.first(where: { $0.name == lastCategory }) {
                selectedCategory = cat
            }
        }
        .onChange(of: selectedCategory) { _, cat in
            lastCategory = cat?.name ?? ""
        }
        .onChange(of: pendingSearchQuery) { _, query in
            guard !query.isEmpty else { return }
            searchText = query
            pendingSearchQuery = ""
        }
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .font(.system(size: 14))

            TextField("搜索影片...", text: $searchText)
                .textFieldStyle(.plain)
                .focused($searchFocused)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                    searchViewModel.query = ""
                    searchViewModel.results = []
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            if searchViewModel.isSearching {
                ProgressView().scaleEffect(0.6)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 4)
        .onChange(of: searchText) { _, newValue in
            searchViewModel.query = newValue
            searchViewModel.search(with: sourceManager.providers)
        }
    }

    // MARK: - Search Results

    private var searchResults: some View {
        Group {
            if searchViewModel.isSearching {
                ProgressView("搜索中...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if searchViewModel.results.isEmpty && !searchText.isEmpty {
                ContentUnavailableView(
                    "无结果",
                    systemImage: "movieclapper",
                    description: Text("未找到与 \"\(searchText)\" 相关的内容")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 140, maximum: 170), spacing: 12)],
                        spacing: 16
                    ) {
                        ForEach(searchViewModel.results) { item in
                            Button { navigateToDetail(item) } label: {
                                MediaCardView(item: item)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    // MARK: - Category Tabs

    private var categoryTabs: some View {
        let grouped = groupCategories(viewModel.categories)

        return VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(grouped.enumerated()), id: \.offset) { _, group in
                HStack(spacing: 0) {
                    Text(group.name)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .frame(width: 36, alignment: .trailing)

                    FlowLayout(spacing: 5) {
                        ForEach(group.categories) { cat in
                            Button {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    searchText = ""
                                    selectedCategory = (selectedCategory?.id == cat.id) ? nil : cat
                                }
                            } label: {
                                Text(cat.name)
                                    .font(.caption)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(
                                        selectedCategory?.id == cat.id
                                            ? Color.orange
                                            : Color.primary.opacity(0.08)
                                    )
                                    .foregroundStyle(
                                        selectedCategory?.id == cat.id ? .white : .primary
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.vertical, 8)
    }

    // Group categories by type
    private func groupCategories(_ cats: [Category]) -> [CategoryGroup] {
        var movie: [Category] = []
        var tv: [Category] = []
        var variety: [Category] = []
        var anime: [Category] = []
        var other: [Category] = []

        for cat in cats {
            let n = cat.name
            if n.contains("电影") { movie.append(cat) }
            else if n.contains("剧") || n.contains("电视") { tv.append(cat) }
            else if n.contains("综艺") { variety.append(cat) }
            else if n.contains("动漫") || n.contains("动画") { anime.append(cat) }
            else { other.append(cat) }
        }

        var groups: [CategoryGroup] = []
        if !movie.isEmpty { groups.append(CategoryGroup(name: "电影", categories: movie)) }
        if !tv.isEmpty { groups.append(CategoryGroup(name: "剧集", categories: tv)) }
        if !variety.isEmpty { groups.append(CategoryGroup(name: "综艺", categories: variety)) }
        if !anime.isEmpty { groups.append(CategoryGroup(name: "动漫", categories: anime)) }
        if !other.isEmpty { groups.append(CategoryGroup(name: "其他", categories: other)) }
        return groups
    }

    // MARK: - Category Content

    private func categoryContent(_ category: Category) -> some View {
        ScrollView {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 140, maximum: 170), spacing: 12)],
                spacing: 16
            ) {
                ForEach(category.items) { item in
                    Button { navigateToDetail(item) } label: {
                        MediaCardView(item: item)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
    }

    // MARK: - All Categories

    private var allCategoriesGrid: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                ForEach(viewModel.categories) { category in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(category.name).font(.callout).fontWeight(.semibold)
                            Spacer()
                            Text("\(category.items.count)").font(.caption).foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal)

                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 12) {
                                ForEach(category.items.prefix(20)) { item in
                                    Button { navigateToDetail(item) } label: {
                                        MediaCardView(item: item)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                }
            }
            .padding(.top, 4)
            .padding(.bottom, 40)
        }
    }

    // MARK: - Loading / Error

    private func loadingView(title: String, detail: String) -> some View {
        VStack(spacing: 16) {
            ProgressView().scaleEffect(1.5)
            Text(title).foregroundStyle(.secondary)
            Text(detail).font(.caption).foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorView(error: String) -> some View {
        VStack(spacing: 16) {
            ContentUnavailableView("加载失败", systemImage: "wifi.slash", description: Text(error))
            Button("重试") {
                Task { await viewModel.loadHomeData(providers: sourceManager.providers) }
            }
            .buttonStyle(.borderedProminent).tint(.orange)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyView: some View {
        VStack(spacing: 16) {
            ContentUnavailableView("暂无内容", systemImage: "film.stack", description: Text("源已连接但未返回数据"))
            Button("重试") {
                Task { await viewModel.loadHomeData(providers: sourceManager.providers) }
            }
            .buttonStyle(.borderedProminent).tint(.orange)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Category Group

struct CategoryGroup {
    let name: String
    let categories: [Category]
}

// MARK: - Flow Layout

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0; y += rowHeight + spacing; rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        let maxX = bounds.maxX
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxX, x > bounds.minX {
                x = bounds.minX; y += rowHeight + spacing; rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: .unspecified)
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
    }
}
