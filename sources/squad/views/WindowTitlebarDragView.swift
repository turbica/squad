import SwiftUI
import AppKit

/// Transparent AppKit backing view placed behind top toolbars so:
/// - Double-clicking zooms/resizes the macOS window (`window?.performZoom(nil)`)
/// - Dragging moves the window smoothly (`window?.performDrag(with:)`)
struct WindowTitlebarDragView: NSViewRepresentable {
    func makeNSView(context: Context) -> TitlebarDragNSView {
        TitlebarDragNSView()
    }

    func updateNSView(_ nsView: TitlebarDragNSView, context: Context) {}
}

final class TitlebarDragNSView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            window?.performZoom(nil)
            return
        }
        window?.performDrag(with: event)
    }
}
