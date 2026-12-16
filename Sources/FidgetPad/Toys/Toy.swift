import AppKit

/// A finger on the toy surface. `p` is in the toy's virtual space (see `ToySpace`).
struct Finger {
    var id: Int32
    var p: CGPoint
    /// Contact size (total capacitance). Roughly 0…2; 0 when driven by the cursor.
    var size: Float = 0
}

/// Turns a finger circling a knob into rotation, like grabbing the knob itself: the
/// turn is the change in the finger's angle around `center`. The trackpad maps 1:1
/// onto the toy, so "the knob's centre" is the matching spot on the pad. Movement
/// right at the centre is ignored, where the angle is meaningless.
struct CircleDrive {
    var center: CGPoint
    var deadZone: CGFloat = 16
    private var trackID: Int32?
    private var lastAngle: Double?

    init(center: CGPoint) { self.center = center }

    /// Turn in radians since the last call (CCW positive), 0 when nothing changed,
    /// or nil when there isn't exactly one finger down.
    mutating func update(_ fingers: [Finger]) -> Double? {
        guard fingers.count == 1, let f = fingers.first else { reset(); return nil }
        let dx = Double(f.p.x - center.x), dy = Double(f.p.y - center.y)
        guard hypot(dx, dy) > Double(deadZone) else { lastAngle = nil; return 0 }
        let a = atan2(dy, dx)
        defer { lastAngle = a; trackID = f.id }
        guard trackID == f.id, let last = lastAngle else { return 0 }
        return CircleDrive.wrap(a - last)
    }

    mutating func reset() { trackID = nil; lastAngle = nil }

    static func wrap(_ a: Double) -> Double {
        var a = a
        while a > .pi { a -= 2 * .pi }
        while a < -.pi { a += 2 * .pi }
        return a
    }
}

/// Every toy is laid out in a fixed virtual space with the trackpad's aspect ratio,
/// so a finger at a spot on the trackpad lands on the same spot of the toy.
enum ToySpace {
    static let width: CGFloat = 420
    static let height: CGFloat = 250
    static var center: CGPoint { CGPoint(x: width / 2, y: height / 2) }
    static var bounds: CGRect { CGRect(x: 0, y: 0, width: width, height: height) }
}

/// A toy draws itself and reacts to fingers on the trackpad and to how hard you press.
protocol Toy: AnyObject {
    var id: String { get }
    var title: String { get }
    var hint: String { get }

    func step(dt: Double)
    /// Draw in `ToySpace` coordinates (origin bottom-left).
    func draw(_ ctx: CGContext)
    /// Fingers currently touching, every frame. Empty when none.
    func fingers(_ fingers: [Finger])
    /// Click force: 0 released, 0…1 during a normal click, 1…2 into a Force Touch deep press.
    func press(_ force: Double)
}

extension Toy {
    func press(_ force: Double) {}
}

/// Deliberately small palette: one surface, one line colour, one accent.
enum Palette {
    static let background = CGColor(red: 0.09, green: 0.09, blue: 0.10, alpha: 1)
    static let surface = CGColor(gray: 1, alpha: 0.07)
    static let line = CGColor(gray: 1, alpha: 0.16)
    static let ink = CGColor(gray: 1, alpha: 0.9)
    static let dim = CGColor(gray: 1, alpha: 0.4)
    static let accent = CGColor(red: 0.45, green: 0.88, blue: 0.72, alpha: 1)

    static func with(_ c: CGColor, alpha: CGFloat) -> CGColor { c.copy(alpha: alpha) ?? c }
}

enum Draw {
    static func text(_ s: String, at p: CGPoint, size: CGFloat, color: CGColor = Palette.dim,
                     weight: NSFont.Weight = .medium, align: NSTextAlignment = .center, in ctx: CGContext) {
        let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        let str = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: NSColor(cgColor: color) ?? .white])
        let w = str.size().width
        var x = p.x
        if align == .center { x -= w / 2 } else if align == .right { x -= w }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        str.draw(at: CGPoint(x: x, y: p.y - size * 0.45))
        NSGraphicsContext.restoreGraphicsState()
    }

    static func circle(_ ctx: CGContext, _ c: CGPoint, _ r: CGFloat, fill: CGColor) {
        ctx.setFillColor(fill)
        ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    }

    static func ring(_ ctx: CGContext, _ c: CGPoint, _ r: CGFloat, color: CGColor, width: CGFloat = 1.5) {
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    }

    static func roundRect(_ ctx: CGContext, _ r: CGRect, radius: CGFloat, fill: CGColor) {
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.setFillColor(fill)
        ctx.fillPath()
    }
}

extension CGPoint {
    func distance(to o: CGPoint) -> CGFloat { hypot(x - o.x, y - o.y) }
}
