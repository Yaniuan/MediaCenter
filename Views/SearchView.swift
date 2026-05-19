import SwiftUI

struct SearchView: View {
    @Environment(SourceManager.self) private var sourceManager
    @Environment(\.navigateToDetail) private var navigateToDetail
    @Environment(SearchViewModel.self) private var viewModel
    @AppStorage("lastSearchQuery") private var lastQuery: String = ""
    @State private var searchText = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索影片...", text: $searchText)
                    .textFieldStyle(.plain).focused($isFocused)
                    .onSubmit {
                        viewModel.query = searchText
                        lastQuery = searchText
                        viewModel.search(with: sourceManager.providers)
                    }
                if !searchText.isEmpty {
                    Button {
                        searchText = ""; viewModel.query = ""; viewModel.results = []
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }.buttonStyle(.plain)
                }
            }
            .padding(10).background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal).padding(.top, 12)

            Group {
                if viewModel.isSearching {
                    ProgressView("搜索中...").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if searchText.isEmpty {
                    ContentUnavailableView("搜索影片", systemImage: "magnifyingglass",
                        description: Text("输入关键词搜索多个源的影片"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.results.isEmpty {
                    ContentUnavailableView("无结果", systemImage: "movieclapper",
                        description: Text("未找到与 \"\(searchText)\" 相关的内容"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 16) {
                            ForEach(viewModel.results, id: \.id) { item in
                                Button { navigateToDetail(item) } label: {
                                    MediaCardView(item: item)
                                }.buttonStyle(.plain)
                            }
                        }.padding()
                    }
                }
            }
        }
        .onChange(of: searchText) { _, v in
            if v.isEmpty { viewModel.results = []; viewModel.query = "" }
        }
        .onAppear {
            isFocused = true
            if !lastQuery.isEmpty && searchText.isEmpty {
                searchText = lastQuery
                viewModel.query = lastQuery
            }
        }
    }
}
