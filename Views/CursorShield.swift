import SwiftUI
import AppKit

/// Transparent overlay that forces arrow cursor over a region,
/// blocking cursor rects registered by underlying views (e.g. hidden WKWebView tracking areas).
final class ShieldView: NSView {
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }

    override func layout() {
        super.layout()
        window?.invalidateCursorRects(for: self)
    }
}

struct CursorShield: NSViewRepresentable {
    func makeNSView(context: Context) -> ShieldView {
        let v = ShieldView()
        v.wantsLayer = true
        v.layer?.backgroundColor = .clear
        return v
    }

    func updateNSView(_ nsView: ShieldView, context: Context) {
        nsView.window?.invalidateCursorRects(for: nsView)
    }
}
