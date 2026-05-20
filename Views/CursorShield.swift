import SwiftUI
import AppKit

/// Transparent overlay that forces arrow cursor over a region,
/// blocking cursor rects registered by underlying views (e.g. hidden WKWebView tracking areas).
final class ShieldView: NSView {
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }
}

struct CursorShield: NSViewRepresentable {
    func makeNSView(context: Context) -> ShieldView { ShieldView() }

    func updateNSView(_ nsView: ShieldView, context: Context) {
        nsView.window?.invalidateCursorRects(for: nsView)
    }
}
