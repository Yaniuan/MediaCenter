import SwiftUI

struct ContentView: View {
    @Environment(SourceManager.self) private var sourceManager
    @Environment(HomeViewModel.self) private var homeViewModel
    @Environment(PlayerViewModel.self) private var playerViewModel

    @AppStorage("lastSidebarTab") private var storedTab: String = ""
    @State private var selectedTab: SidebarTab = .home
    @State private var detailStack: [MediaItem] = []

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(selectedTab: $selectedTab)
                .frame(width: 200)
                .background(.regularMaterial)

            Rectangle()
                .fill(.quaternary)
                .frame(width: 1)

            ZStack {
                if playerViewModel.isPresentingPlayer {
                    PlayerView()
                } else if let item = detailStack.last {
                    VStack(spacing: 0) {
                        HStack {
                            Button {
                                detailStack.removeLast()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "chevron.left")
                                    Text("返回")
                                }
                            }
                            .buttonStyle(.plain)
                            Spacer()
                            Text(item.name).font(.headline).lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.regularMaterial)
                        Rectangle().fill(.quaternary).frame(height: 1)
                        DetailView(item: item)
                    }
                } else {
                    VStack(spacing: 0) {
                        HStack {
                            Text(selectedTab.rawValue)
                                .font(.title3).fontWeight(.semibold)
                            Spacer()
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.regularMaterial)
                        Rectangle().fill(.quaternary).frame(height: 1)
                        detailView
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { restoreTab() }
        .onChange(of: selectedTab) { _, _ in
            detailStack.removeAll()
            storedTab = selectedTab.rawValue
        }
        .onChange(of: playerViewModel.isPresentingPlayer) { _, presenting in
            if presenting { selectedTab = .home }
        }
        .environment(\.navigateToDetail, NavigateToDetailAction { item in
            detailStack.append(item)
        })
    }

    private func restoreTab() {
        if !storedTab.isEmpty, let tab = SidebarTab(rawValue: storedTab) {
            selectedTab = tab
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch selectedTab {
        case .home: HomeView()
        case .search: SearchView()
        case .favorites: FavoritesView()
        case .history: HistoryView()
        case .sources: SourceManagerView()
        case .media: MediaView()
        case .settings: SettingsView()
        }
    }
}

struct NavigateToDetailAction {
    let action: (MediaItem) -> Void
    func callAsFunction(_ item: MediaItem) { action(item) }
}
struct NavigateToDetailKey: EnvironmentKey {
    static let defaultValue = NavigateToDetailAction { _ in }
}
extension EnvironmentValues {
    var navigateToDetail: NavigateToDetailAction {
        get { self[NavigateToDetailKey.self] }
        set { self[NavigateToDetailKey.self] = newValue }
    }
}

enum SidebarTab: String, CaseIterable {
    case home = "首页", search = "搜索", favorites = "收藏", history = "历史"
    case media = "媒体", sources = "源管理", settings = "设置"
    var icon: String {
        switch self {
        case .home: "house.fill"
        case .search: "magnifyingglass"
        case .favorites: "heart.fill"
        case .history: "clock.fill"
        case .media: "play.tv"
        case .sources: "antenna.radiowaves.left.and.right"
        case .settings: "gearshape.fill"
        }
    }
}
