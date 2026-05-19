import SwiftUI
import AppKit

/// Delegate that prevents the window from auto-resizing when SwiftUI content changes
final class FixedSizeWindowDelegate: NSObject, NSWindowDelegate {
    var targetSize = NSSize(width: 1200, height: 820)
    var minSize = NSSize(width: 900, height: 600)
    var hasSetInitial = false

    func windowDidResize(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        // Only prevent auto-resize, allow user-initiated resizing (which sets a flag)
        let current = window.frame.size
        if !hasSetInitial {
            window.setContentSize(targetSize)
            window.minSize = minSize
            hasSetInitial = true
        }
    }
}

@main
struct MediaCenterApp: App {
    @State private var sourceManager = SourceManager()
    @State private var homeViewModel = HomeViewModel()
    @State private var searchViewModel = SearchViewModel()
    @State private var playerViewModel = PlayerViewModel()
    @State private var favoritesViewModel = FavoritesViewModel()
    @State private var detailViewModel = DetailViewModel()
    private let windowDelegate = FixedSizeWindowDelegate()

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
                .onAppear {
                    DispatchQueue.main.async {
                        NSApp.activate(ignoringOtherApps: true)
                        if let window = NSApp.windows.first(where: { $0.contentView != nil }) {
                            window.delegate = windowDelegate
                            window.setContentSize(NSSize(width: 1200, height: 820))
                            window.minSize = NSSize(width: 900, height: 600)
                        }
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
