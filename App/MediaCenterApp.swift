import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// NSView subclass that ensures default arrow cursor for areas without explicit cursor rects
final class ContentHostView: NSView {
    override func resetCursorRects() {
        super.resetCursorRects()
        // Add arrow cursor as fallback for the entire view area
        // Subviews with explicit cursor rects (e.g., WKWebView links, buttons) will override this
        addCursorRect(bounds, cursor: .arrow)
    }
}

/// Wraps SwiftUI content in a custom NSView with default arrow cursor
struct ContentHost: NSViewRepresentable {
    func makeNSView(context: Context) -> ContentHostView { ContentHostView() }

    func updateNSView(_ nsView: ContentHostView, context: Context) {
        nsView.window?.invalidateCursorRects(for: nsView)
    }
}

@main
struct MediaCenterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @State private var sourceManager = SourceManager()
    @State private var homeViewModel = HomeViewModel()
    @State private var searchViewModel = SearchViewModel()
    @State private var playerViewModel = PlayerViewModel()
    @State private var favoritesViewModel = FavoritesViewModel()
    @State private var detailViewModel = DetailViewModel()
    @State private var messagesViewModel = MessagesViewModel()
    @State private var persistentWebViewManager = PersistentWebViewManager()

    init() {
        UserDefaults.standard.register(defaults: [
            "playbackVolume": 0.8,
            "playbackRate": 1.0,
            "maxHistoryCount": 100,
        ])
    }

    var body: some Scene {
        WindowGroup {
            ContentHost()
                .ignoresSafeArea()
                .overlay {
                    ContentView()
                        .environment(sourceManager)
                        .environment(homeViewModel)
                        .environment(searchViewModel)
                        .environment(playerViewModel)
                        .environment(favoritesViewModel)
                        .environment(detailViewModel)
                        .environment(messagesViewModel)
                        .environment(persistentWebViewManager)
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1200, height: 820)
        .windowResizability(.contentMinSize)
    }
}
