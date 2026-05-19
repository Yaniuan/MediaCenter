import SwiftUI

struct ContentView: View {
    @Environment(SourceManager.self) private var sourceManager
    @Environment(HomeViewModel.self) private var homeViewModel
    @Environment(PlayerViewModel.self) private var playerViewModel

    @State private var selectedTab: SidebarTab = .home

    var body: some View {
        NavigationSplitView {
            SidebarView(selectedTab: $selectedTab)
                .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 250)
        } detail: {
            ZStack {
                if playerViewModel.isPresentingPlayer {
                    PlayerView()
                        .preferredColorScheme(.dark)
                } else {
                    NavigationStack {
                        detailView
                            .navigationDestination(for: MediaItem.self) { item in
                                DetailView(item: item)
                            }
                    }
                }
            }
        }
        .background(.ultraThinMaterial)
        .onChange(of: playerViewModel.isPresentingPlayer) { _, presenting in
            if presenting {
                selectedTab = .home
            }
        }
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
