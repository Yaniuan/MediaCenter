import SwiftUI
import AppKit

@main
struct MediaCenterApp: App {
    @State private var sourceManager = SourceManager()
    @State private var homeViewModel = HomeViewModel()
    @State private var searchViewModel = SearchViewModel()
    @State private var playerViewModel = PlayerViewModel()
    @State private var favoritesViewModel = FavoritesViewModel()
    @State private var detailViewModel = DetailViewModel()
    @State private var messagesViewModel = MessagesViewModel()
    @State private var persistentWebViewManager = PersistentWebViewManager()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(sourceManager)
                .environment(homeViewModel)
                .environment(searchViewModel)
                .environment(playerViewModel)
                .environment(favoritesViewModel)
                .environment(detailViewModel)
                .environment(messagesViewModel)
                .environment(persistentWebViewManager)
                .onAppear {
                    DispatchQueue.main.async {
                        NSApp.activate(ignoringOtherApps: true)
                        if let window = NSApp.mainWindow ?? NSApp.keyWindow {
                            window.setContentSize(NSSize(width: 1200, height: 820))
                            window.minSize = NSSize(width: 900, height: 600)
                        }
                    }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1200, height: 820)
    }
}
