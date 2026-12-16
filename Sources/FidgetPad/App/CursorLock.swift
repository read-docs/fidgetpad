import AppKit

/// Hides the cursor and freezes it in place, so trackpad movement only drives the toy.
/// Clicks still arrive at the frozen spot, which is inside the toy panel.
///
/// fidgetpad never becomes the active app (the panel takes keys on its own), and macOS
/// ignores cursor hiding from background apps unless the connection opts in with the
/// private "SetsCursorInBackground" property. That's looked up at runtime like every
/// other private symbol; without it we fall back to NSCursor.hide().
final class CursorLock {
    static let shared = CursorLock()
    private(set) var engaged = false
    private var hiddenWith: HideMethod?

    private enum HideMethod { case background, appKit }

    private typealias DefaultConnection = @convention(c) () -> Int32
    private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32

    private lazy var allowBackgroundHiding: Bool = {
        let h = dlopen(nil, RTLD_NOW)
        guard let c = dlsym(h, "_CGSDefaultConnection"), let s = dlsym(h, "CGSSetConnectionProperty") else { return false }
        let conn = unsafeBitCast(c, to: DefaultConnection.self)()
        let set = unsafeBitCast(s, to: SetProperty.self)
        return set(conn, conn, "SetsCursorInBackground" as CFString, kCFBooleanTrue) == 0
    }()

    /// `point` is in AppKit global coordinates (origin bottom-left of the main screen).
    func engage(at point: CGPoint) {
        guard !engaged else { return }
        engaged = true
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        CGWarpMouseCursorPosition(CGPoint(x: point.x, y: primaryHeight - point.y))
        CGAssociateMouseAndMouseCursorPosition(0)
        if allowBackgroundHiding {
            CGDisplayHideCursor(CGMainDisplayID())
            hiddenWith = .background
        } else {
            NSCursor.hide()
            hiddenWith = .appKit
        }
    }

    func release() {
        guard engaged else { return }
        engaged = false
        CGAssociateMouseAndMouseCursorPosition(1)
        switch hiddenWith {
        case .background: CGDisplayShowCursor(CGMainDisplayID())
        case .appKit: NSCursor.unhide()
        case nil: break
        }
        hiddenWith = nil
    }
}
