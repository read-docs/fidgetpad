import AppKit

/// Hides the cursor and pins it in place, so trackpad movement only drives the toy.
/// Clicks still arrive at the pinned spot, which is inside the toy panel.
///
/// fidgetpad never becomes the active app (the panel takes keys on its own), and macOS
/// is unreliable about cursor state for background apps: it ignores hiding unless the
/// connection opts in with the private "SetsCursorInBackground" property, and the
/// mouse/cursor decoupling can be reset by other apps. So besides setting everything
/// up once, a 120 Hz guard re-pins the cursor and re-hides it if anything undid that.
final class CursorLock {
    static let shared = CursorLock()
    private(set) var engaged = false
    private var lockPoint = CGPoint.zero          // Quartz global coordinates (top-left origin)
    private var hideCount = 0
    private var guardTimer: Timer?

    private typealias DefaultConnection = @convention(c) () -> Int32
    private typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
    private typealias IsVisible = @convention(c) () -> Bool

    private let cursorIsVisible: IsVisible? = {
        dlsym(dlopen(nil, RTLD_NOW), "CGCursorIsVisible").map { unsafeBitCast($0, to: IsVisible.self) }
    }()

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
        lockPoint = CGPoint(x: point.x, y: primaryHeight - point.y)
        // Warping normally mutes real input for 250 ms; we warp often, so turn that off.
        CGEventSource(stateID: .combinedSessionState)?.localEventsSuppressionInterval = 0
        CGWarpMouseCursorPosition(lockPoint)
        CGAssociateMouseAndMouseCursorPosition(0)
        hide()
        let t = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in self?.enforce() }
        RunLoop.main.add(t, forMode: .common)
        guardTimer = t
    }

    func release() {
        guard engaged else { return }
        engaged = false
        guardTimer?.invalidate()
        guardTimer = nil
        CGAssociateMouseAndMouseCursorPosition(1)
        while hideCount > 0 {
            if allowBackgroundHiding { CGDisplayShowCursor(CGMainDisplayID()) } else { NSCursor.unhide() }
            hideCount -= 1
        }
    }

    private func hide() {
        if allowBackgroundHiding { CGDisplayHideCursor(CGMainDisplayID()) } else { NSCursor.hide() }
        hideCount += 1
    }

    private func enforce() {
        guard engaged else { return }
        if let loc = CGEvent(source: nil)?.location, hypot(loc.x - lockPoint.x, loc.y - lockPoint.y) > 0.5 {
            CGWarpMouseCursorPosition(lockPoint)
            CGAssociateMouseAndMouseCursorPosition(0)
        }
        // Something showed it again (often the app underneath): hide it again. The
        // count stays balanced because release() shows it exactly as often.
        if cursorIsVisible?() == true && hideCount < 500 { hide() }
    }
}
