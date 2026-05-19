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
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
                .environment(sourceManager)
                .environment(homeViewModel)
                .environment(searchViewModel)
                .environment(playerViewModel)
                .environment(favoritesViewModel)
                .environment(detailViewModel)
                .fixedWindowSize()
                .onAppear {
                    DispatchQueue.main.async {
                        NSApp.activate(ignoringOtherApps: true)
                    }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1200, height: 820)

        Settings {
            SettingsView()
                .preferredColorScheme(.dark)
        }
    }
}

/// View modifier that locks the window size after initial layout
struct FixedWindowSizeModifier: ViewModifier {
    @State private var didLock = false

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { _ in
                    Color.clear
                        .onAppear {
                            guard !didLock else { return }
                            didLock = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                guard let window = NSApp.mainWindow ?? NSApp.keyWindow else { return }
                                let target = NSSize(width: 1200, height: 820)
                                let min = NSSize(width: 900, height: 600)
                                window.minSize = min
                                if window.frame.size.width < min.width || window.frame.size.height < min.height {
                                    window.setContentSize(target)
                                }
                            }
                        }
                }
            )
    }
}

extension View {
    func fixedWindowSize() -> some View {
        modifier(FixedWindowSizeModifier())
    }
}
