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

/// Utility to clear stuck NSTrackingAreas on the window content view
enum CursorFix {
    static func purge() {
        guard let cv = NSApp.keyWindow?.contentView else { return }
        let before = cv.trackingAreas.count
        cv.trackingAreas.forEach { cv.removeTrackingArea($0) }
        // Re-add a single tracking area for basic mouse events
        let area = NSTrackingArea(
            rect: cv.bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow, .inVisibleRect],
            owner: cv,
            userInfo: nil
        )
        cv.addTrackingArea(area)
        AppLogger.log("CursorFix: purged \(before) tracking areas, re-added 1")
    }
}
