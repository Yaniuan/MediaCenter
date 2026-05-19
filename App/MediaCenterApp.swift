import SwiftUI
import AppKit

/// Observer that blocks programmatic window resizes
final class WindowResizeBlocker {
    private var isLiveResizing = false
    private var targetSize: NSSize?
    private var observations: [NSObjectProtocol] = []

    func attach(to window: NSWindow) {
        targetSize = window.frame.size
        let center = NotificationCenter.default

        observations = [
            center.addObserver(forName: NSWindow.willStartLiveResizeNotification, object: window, queue: .main) { [weak self] _ in
                self?.isLiveResizing = true
            },
            center.addObserver(forName: NSWindow.didEndLiveResizeNotification, object: window, queue: .main) { [weak self] n in
                self?.isLiveResizing = false
                if let w = n.object as? NSWindow {
                    self?.targetSize = w.frame.size
                }
            },
            center.addObserver(forName: NSWindow.didResizeNotification, object: window, queue: .main) { [weak self] _ in
                guard let self, !self.isLiveResizing, let target = self.targetSize else { return }
                let current = window.frame.size
                let dw = abs(current.width - target.width)
                let dh = abs(current.height - target.height)
                // If change is small (likely auto-resize), snap back
                if dw > 1 || dh > 1 {
                    window.setContentSize(NSSize(
                        width: target.width,
                        height: target.height
                    ))
                }
            }
        ]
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
    private let resizeBlocker = WindowResizeBlocker()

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
                .onAppear {
                    DispatchQueue.main.async {
                        NSApp.activate(ignoringOtherApps: true)
                        if let window = NSApp.mainWindow ?? NSApp.keyWindow {
                            window.setContentSize(NSSize(width: 1200, height: 820))
                            window.minSize = NSSize(width: 900, height: 600)
                            resizeBlocker.attach(to: window)
                        }
                    }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1200, height: 820)
    }
}
