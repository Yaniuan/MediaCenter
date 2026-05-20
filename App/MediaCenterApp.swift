import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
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
            ContentView()
                .environment(sourceManager)
                .environment(homeViewModel)
                .environment(searchViewModel)
                .environment(playerViewModel)
                .environment(favoritesViewModel)
                .environment(detailViewModel)
                .environment(messagesViewModel)
                .environment(persistentWebViewManager)
                .onAppear { CursorFix.purge() }
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1200, height: 820)
        .windowResizability(.contentMinSize)
    }
}

/// Clears stuck tracking areas and adds a fallback arrow-cursor tracking area
enum CursorFix {
    static var hasPatched = false

    static func purge() {
        guard let cv = NSApp.keyWindow?.contentView, !hasPatched else { return }
        hasPatched = true

        // Add an invisible subview with cursorUpdate handler as fallback.
        // Child views' NSTrackingAreas take precedence via hit-testing order.
        let handler = CursorHandler.shared
        handler.frame = cv.bounds
        cv.addSubview(handler, positioned: .below, relativeTo: nil)  // bottom: child cursors win

        let area = NSTrackingArea(
            rect: cv.bounds,
            options: [.cursorUpdate, .activeInKeyWindow, .inVisibleRect],
            owner: handler,
            userInfo: nil
        )
        handler.addTrackingArea(area)
        AppLogger.log("CursorFix: added fallback arrow-cursor handler")
    }
}

final class CursorHandler: NSView {
    static let shared = CursorHandler(frame: .zero)

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.arrow.set()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil  // transparent to mouse events
    }
}
