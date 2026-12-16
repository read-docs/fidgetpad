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

/// A named look for the toy panel: a background, whether it is dark, and a default accent.
/// The neutral colours (surface, lines, text) are derived: white on dark, black on light.
struct Theme {
    let background: CGColor
    let dark: Bool
    let accent: CGColor

    static var systemIsDark: Bool {
        NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    static func named(_ choice: ThemeChoice, systemDark: Bool) -> Theme {
        switch choice {
        case .system: return named(systemDark ? .graphite : .paper, systemDark: systemDark)
        case .graphite: return Theme(background: CGColor(red: 0.09, green: 0.09, blue: 0.10, alpha: 1), dark: true,
                                     accent: CGColor(red: 0.45, green: 0.88, blue: 0.72, alpha: 1))
        case .midnight: return Theme(background: CGColor(red: 0.05, green: 0.07, blue: 0.13, alpha: 1), dark: true,
                                     accent: CGColor(red: 0.55, green: 0.72, blue: 1.0, alpha: 1))
        case .paper: return Theme(background: CGColor(red: 0.96, green: 0.96, blue: 0.95, alpha: 1), dark: false,
                                  accent: CGColor(red: 0.08, green: 0.55, blue: 0.45, alpha: 1))
        case .sand: return Theme(background: CGColor(red: 0.94, green: 0.91, blue: 0.85, alpha: 1), dark: false,
                                 accent: CGColor(red: 0.82, green: 0.40, blue: 0.18, alpha: 1))
        }
    }
}

/// Deliberately small palette: one surface, one line colour, one accent.
/// Set from the user's theme by `Palette.apply`; toys read it every frame.
enum Palette {
    private(set) static var background = CGColor(red: 0.09, green: 0.09, blue: 0.10, alpha: 1)
    private(set) static var surface = CGColor(gray: 1, alpha: 0.07)
    private(set) static var line = CGColor(gray: 1, alpha: 0.16)
    private(set) static var ink = CGColor(gray: 1, alpha: 0.9)
    private(set) static var dim = CGColor(gray: 1, alpha: 0.4)
    private(set) static var accent = CGColor(red: 0.45, green: 0.88, blue: 0.72, alpha: 1)

    static func apply(_ theme: Theme, accent custom: CGColor?) {
        let g: CGFloat = theme.dark ? 1 : 0
        background = theme.background
        surface = CGColor(gray: g, alpha: theme.dark ? 0.07 : 0.06)
        line = CGColor(gray: g, alpha: theme.dark ? 0.16 : 0.18)
        ink = CGColor(gray: g, alpha: theme.dark ? 0.9 : 0.85)
        dim = CGColor(gray: g, alpha: theme.dark ? 0.4 : 0.5)
        accent = custom ?? theme.accent
    }

    /// Applies the theme and accent the user picked.
    static func applySettings() {
        let s = Settings.shared
        apply(Theme.named(s.theme, systemDark: Theme.systemIsDark), accent: CGColor.fromHex(s.accentHex))
    }

    static func with(_ c: CGColor, alpha: CGFloat) -> CGColor { c.copy(alpha: alpha) ?? c }
}

extension CGColor {
    /// Parses "#RRGGBB"; nil for anything else.
    static func fromHex(_ hex: String) -> CGColor? {
        let h = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
        return CGColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                       blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    var hexString: String? {
        guard let c = converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil),
              let comps = c.components, comps.count >= 3 else { return nil }
        let v = comps.prefix(3).map { Int((max(0, min(1, $0)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", v[0], v[1], v[2])
    }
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
