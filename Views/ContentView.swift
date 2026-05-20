import SwiftUI

struct ContentView: View {
    @Environment(SourceManager.self) private var sourceManager
    @Environment(HomeViewModel.self) private var homeViewModel
    @Environment(PlayerViewModel.self) private var playerViewModel
    @Environment(SearchViewModel.self) private var searchViewModel
    @Environment(FavoritesViewModel.self) private var favoritesViewModel

    @AppStorage("lastSidebarTab") private var storedTab: String = ""
    @Environment(MessagesViewModel.self) private var messagesViewModel
    @State private var showMessages = false
    @State private var selectedTab: SidebarTab = .home
    @State private var detailStack: [MediaItem] = []
    @State private var isSidebarVisible = true

    var body: some View {
        HStack(spacing: 0) {
            if isSidebarVisible {
                SidebarView(selectedTab: $selectedTab)
                    .frame(width: 200)
                    .background(.regularMaterial)
                    .transition(.move(edge: .leading))
            }

            if isSidebarVisible {
                Rectangle()
                    .fill(.quaternary)
                    .frame(width: 1)
            }

            VStack(spacing: 0) {
                // Header bar
                headerBar
                Rectangle().fill(.quaternary).frame(height: 1)

                // Content - all views always in tree to prevent window resize
                ZStack {
                    // MediaView (always alive for persistent webviews)
                    MediaView()
                        .opacity(selectedTab == .media && detailStack.isEmpty ? 1 : 0)
                        .allowsHitTesting(selectedTab == .media && detailStack.isEmpty)

                    // Home/Favorites/History/Sources/Settings - each toggles independently
                    HomeView()
                        .opacity(selectedTab == .home && !playerViewModel.isPresentingPlayer && detailStack.isEmpty ? 1 : 0)
                        .allowsHitTesting(selectedTab == .home && !playerViewModel.isPresentingPlayer && detailStack.isEmpty)
                    FavoritesView()
                        .opacity(selectedTab == .favorites && detailStack.isEmpty ? 1 : 0)
                        .allowsHitTesting(selectedTab == .favorites && detailStack.isEmpty)
                    HistoryView()
                        .opacity(selectedTab == .history && detailStack.isEmpty ? 1 : 0)
                        .allowsHitTesting(selectedTab == .history && detailStack.isEmpty)
                    SourceManagerView()
                        .opacity(selectedTab == .sources && detailStack.isEmpty ? 1 : 0)
                        .allowsHitTesting(selectedTab == .sources && detailStack.isEmpty)
                    SettingsView()
                        .opacity(selectedTab == .settings && detailStack.isEmpty ? 1 : 0)
                        .allowsHitTesting(selectedTab == .settings && detailStack.isEmpty)

                    // Player: fullscreen when on home tab; hidden (but audio continues) when on other tabs
                    PlayerView()
                        .opacity(playerViewModel.isPresentingPlayer && selectedTab == .home ? 1 : 0)
                        .allowsHitTesting(playerViewModel.isPresentingPlayer && selectedTab == .home)

                    // Detail - hidden when player is active
                    DetailView(item: detailStack.last ?? MediaItem(id: "", name: "", cover: "", year: nil, area: nil, type: nil, sourceKey: "", remarks: nil))
                        .opacity(detailStack.isEmpty || playerViewModel.isPresentingPlayer ? 0 : 1)
                        .allowsHitTesting(!detailStack.isEmpty && !playerViewModel.isPresentingPlayer)

                    // Topmost cursor shield: block WebView NSTrackingArea leakage to other views
                    if !(selectedTab == .media && detailStack.isEmpty) {
                        CursorShield()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Floating "return to player" button when playing on other tabs
                .overlay(alignment: .bottomTrailing) {
                    if playerViewModel.isPresentingPlayer && selectedTab != .home {
                        Button {
                            selectedTab = .home
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "play.fill")
                                Text("回到播放器")
                            }
                            .font(.callout)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                            .shadow(radius: 8)
                        }
                        .buttonStyle(.plain)
                        .padding(16)
                    }
                }
            }
        }
        .frame(minWidth: 900, idealWidth: 1200, minHeight: 600, idealHeight: 820)
        .preferredColorScheme(.dark)
        .overlay { MessagesPanel(isPresented: $showMessages) }
        .onAppear { restoreTab() }
        .onChange(of: selectedTab) { oldTab, newTab in
            detailStack.removeAll()
            storedTab = newTab.rawValue
            purgeCursorTrackingAreas()
            // Auto-pause when leaving home tab while playing
            if oldTab == .home && newTab != .home && playerViewModel.isPresentingPlayer {
                playerViewModel.isPlaying = false
            }
            // Auto-resume when returning to home if was playing
            if oldTab != .home && newTab == .home && playerViewModel.isPresentingPlayer {
                playerViewModel.isPlaying = true
            }
        }
        .onChange(of: selectedTab) { _, newTab in
            // Reload data when switching to these tabs
            if newTab == .history || newTab == .favorites {
                favoritesViewModel.loadAll()
            }
        }
        .onChange(of: playerViewModel.isPresentingPlayer) { _, presenting in
            if presenting {
                detailStack.removeAll()
                selectedTab = .home
            }
        }
        .environment(\.navigateToDetail, NavigateToDetailAction { item in
            detailStack.append(item)
        })
        .environment(\.searchAction, SearchAction { query in
            UserDefaults.standard.set(query, forKey: "pendingSearchQuery")
            selectedTab = .home
            searchViewModel.query = query
            Task { searchViewModel.search(with: sourceManager.providers) }
        })
    }

    @ViewBuilder
    private var headerBar: some View {
        if let item = detailStack.last {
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
        } else {
            HStack {
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        isSidebarVisible.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isSidebarVisible ? "sidebar.left" : "sidebar.right")
                            .font(.title3)
                        Text(isSidebarVisible ? "收起" : "展开")
                            .font(.caption)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.quaternary)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .help(isSidebarVisible ? "收起侧边栏" : "展开侧边栏")
                Text(selectedTab.rawValue)
                    .font(.title3).fontWeight(.semibold)
                Spacer()
                if selectedTab == .home {
                    Button {
                        showMessages = true
                    } label: {
                        Image(systemName: "bell.fill")
                            .font(.title3)
                    }
                    .buttonStyle(.plain)
                    .overlay(alignment: .topTrailing) {
                        if messagesViewModel.unreadCount > 0 {
                            Text("\(messagesViewModel.unreadCount)")
                                .font(.caption2).fontWeight(.bold)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4).padding(.vertical, 1)
                                .background(.red)
                                .clipShape(Capsule())
                                .offset(x: 8, y: -4)
                        }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.regularMaterial)
        }
    }

    private func purgeCursorTrackingAreas() {
        // WKWebView tracking areas can persist on the window even after WebView is hidden.
        // Force-clear all cursor rects on the window content view.
        if let cv = NSApp.keyWindow?.contentView {
            cv.trackingAreas.forEach { cv.removeTrackingArea($0) }
            cv.window?.invalidateCursorRects(for: cv)
            cv.window?.resetCursorRects()
        }
    }

    private func restoreTab() {
        if !storedTab.isEmpty, let tab = SidebarTab(rawValue: storedTab) {
            selectedTab = tab
        }
    }


}

// MARK: - NavigateToDetail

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

// MARK: - SearchAction

struct SearchAction {
    let action: (String) -> Void
    func callAsFunction(_ query: String) { action(query) }
}
struct SearchActionKey: EnvironmentKey {
    static let defaultValue = SearchAction { _ in }
}
extension EnvironmentValues {
    var searchAction: SearchAction {
        get { self[SearchActionKey.self] }
        set { self[SearchActionKey.self] = newValue }
    }
}

enum SidebarTab: String, CaseIterable {
    case home = "首页", favorites = "收藏", history = "历史"
    case media = "媒体", sources = "源管理", settings = "设置"
    var icon: String {
        switch self {
        case .home: "house.fill"
        case .favorites: "heart.fill"
        case .history: "clock.fill"
        case .media: "play.tv"
        case .sources: "antenna.radiowaves.left.and.right"
        case .settings: "gearshape.fill"
        }
    }
}
