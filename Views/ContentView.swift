import SwiftUI

struct ContentView: View {
    @Environment(SourceManager.self) private var sourceManager
    @Environment(HomeViewModel.self) private var homeViewModel
    @Environment(PlayerViewModel.self) private var playerViewModel

    @State private var selectedTab: SidebarTab = .home
    @State private var detailStack: [MediaItem] = []

    var body: some View {
        NavigationSplitView {
            SidebarView(selectedTab: $selectedTab)
                .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 250)
        } detail: {
            ZStack {
                if playerViewModel.isPresentingPlayer {
                    PlayerView()
                        .preferredColorScheme(.dark)
                } else if let item = detailStack.last {
                    // Detail page without NavigationStack to avoid window resize
                    VStack(spacing: 0) {
                        // Custom back button bar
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
                            Text(item.name)
                                .font(.headline)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.regularMaterial)
                        Divider()
                        DetailView(item: item)
                    }
                } else {
                    detailView
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial)
        .onChange(of: selectedTab) { _, _ in
            detailStack.removeAll()
        }
        .onChange(of: playerViewModel.isPresentingPlayer) { _, presenting in
            if presenting { selectedTab = .home }
        }
        .environment(\.navigateToDetail, NavigateToDetailAction { item in
            detailStack.append(item)
        })
    }

    @ViewBuilder
    private var detailView: some View {
        switch selectedTab {
        case .home:
            HomeView()
        case .search:
            SearchView()
        case .favorites:
            FavoritesView()
        case .history:
            HistoryView()
        case .sources:
            SourceManagerView()
        case .settings:
            SettingsView()
        }
    }
}

// MARK: - Custom navigation action via Environment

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
    case home = "首页"
    case search = "搜索"
    case favorites = "收藏"
    case history = "历史"
    case sources = "源管理"
    case settings = "设置"

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .search: return "magnifyingglass"
        case .favorites: return "heart.fill"
        case .history: return "clock.fill"
        case .sources: return "antenna.radiowaves.left.and.right"
        case .settings: return "gearshape.fill"
        }
    }
}
