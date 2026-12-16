import AppKit

/// Hides the cursor and freezes it in place, so trackpad movement only drives the toy.
/// Clicks still arrive at the frozen spot, which is inside the toy panel.
final class CursorLock {
    static let shared = CursorLock()
    private(set) var engaged = false
    private var hidden = false
    private var activeObserver: Any?

    /// `point` is in AppKit global coordinates (origin bottom-left of the main screen).
    func engage(at point: CGPoint) {
        guard !engaged else { return }
        engaged = true
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        CGWarpMouseCursorPosition(CGPoint(x: point.x, y: primaryHeight - point.y))
        CGAssociateMouseAndMouseCursorPosition(0)
        // Hiding only sticks while we're the active app; activation can lag a frame.
        if NSApp.isActive {
            hide()
        } else {
            activeObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self, self.engaged else { return }
                self.hide()
            }
        }
    }

    func release() {
        guard engaged else { return }
        engaged = false
        if let o = activeObserver { NotificationCenter.default.removeObserver(o) }
        activeObserver = nil
        CGAssociateMouseAndMouseCursorPosition(1)
        if hidden { NSCursor.unhide(); hidden = false }
    }

    private func hide() {
        guard !hidden else { return }
        NSCursor.hide()
        hidden = true
    }
}
