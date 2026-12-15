import AppKit

/// A toy draws itself with Core Graphics and reacts to trackpad touches and the cursor.
/// All coordinates are in view points, origin bottom-left (AppKit default).
protocol Toy: AnyObject {
    var id: String { get }
    var title: String { get }
    var symbol: String { get }
    var hint: String { get }

    /// Advance physics. `size` is the canvas size.
    func step(dt: Double, size: CGSize)
    func draw(_ ctx: CGContext, size: CGSize)

    /// Raw trackpad contacts (only delivered while the panel is visible).
    func touches(_ touches: [Touch], size: CGSize)

    func mouseDown(_ p: CGPoint, size: CGSize)
    func mouseDragged(_ p: CGPoint, size: CGSize)
    func mouseUp(_ p: CGPoint, size: CGSize)
    func mouseMoved(_ p: CGPoint?, size: CGSize)

    func didAppear()
}

extension Toy {
    func touches(_ touches: [Touch], size: CGSize) {}
    func mouseDown(_ p: CGPoint, size: CGSize) {}
    func mouseDragged(_ p: CGPoint, size: CGSize) {}
    func mouseUp(_ p: CGPoint, size: CGSize) {}
    func mouseMoved(_ p: CGPoint?, size: CGSize) {}
    func didAppear() {}
}

/// Shared look. Original palette: ink on a warm dark plate, with a mint/coral accent pair.
enum Palette {
    static let plate = CGColor(red: 0.13, green: 0.12, blue: 0.15, alpha: 1)
    static let plateHi = CGColor(red: 0.20, green: 0.19, blue: 0.23, alpha: 1)
    static let ink = CGColor(red: 0.93, green: 0.91, blue: 0.88, alpha: 1)
    static let dim = CGColor(red: 0.93, green: 0.91, blue: 0.88, alpha: 0.35)
    static let mint = CGColor(red: 0.42, green: 0.90, blue: 0.74, alpha: 1)
    static let coral = CGColor(red: 1.00, green: 0.47, blue: 0.40, alpha: 1)
    static let butter = CGColor(red: 1.00, green: 0.83, blue: 0.42, alpha: 1)

    static func with(_ c: CGColor, alpha: CGFloat) -> CGColor { c.copy(alpha: alpha) ?? c }
}

/// Small helpers for drawing text in a CGContext.
enum TextDraw {
    static func draw(_ s: String, at p: CGPoint, size: CGFloat, color: CGColor,
                     weight: NSFont.Weight = .medium, align: NSTextAlignment = .center,
                     in ctx: CGContext) {
        let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(cgColor: color) ?? .white]
        let str = NSAttributedString(string: s, attributes: attrs)
        let w = str.size().width
        var x = p.x
        if align == .center { x -= w / 2 } else if align == .right { x -= w }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        str.draw(at: CGPoint(x: x, y: p.y - size * 0.4))
        NSGraphicsContext.restoreGraphicsState()
    }
}
