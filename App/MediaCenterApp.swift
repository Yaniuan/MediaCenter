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

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
    }

    var body: some Scene {
        // Main content window
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
                .environment(sourceManager)
                .environment(homeViewModel)
                .environment(searchViewModel)
                .environment(playerViewModel)
                .environment(favoritesViewModel)
                .environment(detailViewModel)
                .onAppear {
                    DispatchQueue.main.async {
                        NSApp.activate(ignoringOtherApps: true)
                    }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1200, height: 820)
        .windowResizability(.contentMinSize)

        // Player window — independent so it can go fullscreen
        WindowGroup(id: "player") {
            PlayerView()
                .preferredColorScheme(.dark)
                .environment(sourceManager)
                .environment(playerViewModel)
                .environment(favoritesViewModel)
                .environment(detailViewModel)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 960, height: 580)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        Settings {
            SettingsView()
                .preferredColorScheme(.dark)
        }
    }
}
