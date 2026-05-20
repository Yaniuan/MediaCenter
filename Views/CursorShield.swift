import SwiftUI
import AppKit

/// Transparent overlay that forces arrow cursor, with click-through.
/// Cursor rect registers arrow, but hitTest returns nil so events pass to views below.
final class ShieldView: NSView {
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .arrow)
    }

    override func layout() {
        super.layout()
        window?.invalidateCursorRects(for: self)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil  // Click-through: let events reach views behind this shield
    }
}

struct CursorShield: NSViewRepresentable {
    func makeNSView(context: Context) -> ShieldView { ShieldView() }

    func updateNSView(_ nsView: ShieldView, context: Context) {
        nsView.window?.invalidateCursorRects(for: nsView)
    }
}
