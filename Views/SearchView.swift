import SwiftUI

struct SearchView: View {
    @Environment(SourceManager.self) private var sourceManager
    @Environment(SearchViewModel.self) private var viewModel
    @State private var searchText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if viewModel.isSearching {
                ProgressView("搜索中...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if searchText.isEmpty {
                ContentUnavailableView(
                    "搜索影片",
                    systemImage: "magnifyingglass",
                    description: Text("输入关键词搜索多个源的影片")
                )
            } else if viewModel.results.isEmpty {
                ContentUnavailableView(
                    "无结果",
                    systemImage: "movieclapper",
                    description: Text("未找到与 \"\(searchText)\" 相关的内容")
                )
            } else {
                ScrollView {
                    LazyVGrid(
                        columns: [
                            GridItem(.adaptive(minimum: 150, maximum: 180), spacing: 12)
                        ],
                        spacing: 16
                    ) {
                        ForEach(viewModel.results) { item in
                            NavigationLink(value: item) {
                                MediaCardView(item: item)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                }
            }
        }
        .searchable(text: $searchText, prompt: "搜索影片...")
        .onChange(of: searchText) { _, newValue in
            viewModel.query = newValue
            viewModel.search(with: sourceManager.providers)
        }
    }
}
