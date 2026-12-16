import AppKit

/// A joystick. Where your finger lands is the centre; moving away tilts the stick.
/// It hits an eight-sided gate at the rim with a click at each corner, and settles
/// back into the centre detent. Click for the stick button.
final class JoystickToy: Toy {
    let id = "joystick"
    let title = "Joystick"
    let hint = "Touch anywhere, push in any direction. Click to fire."

    private let throwRadius: CGFloat = 60
    private var origin: CGPoint?
    private var fingerID: Int32?
    private var offset = CGVector.zero          // raw finger offset
    private var shown = CGVector.zero           // animated stick position
    private var atRim = false
    private var sector = -1
    private var outOfCentre = false
    private var pressed = false
    private var flash: Double = 0
    private var shots = 0

    func fingers(_ fingers: [Finger]) {
        guard let f = fingers.first(where: { $0.id == fingerID }) ?? fingers.first else {
            origin = nil; fingerID = nil; offset = .zero; atRim = false; sector = -1; outOfCentre = false
            return
        }
        if f.id != fingerID { fingerID = f.id; origin = f.p }
        guard let o = origin else { return }
        // Finger travel on the pad is small; scale it up so the throw is comfortable.
        offset = CGVector(dx: (f.p.x - o.x) * 1.4, dy: (f.p.y - o.y) * 1.4)
        let d = hypot(offset.dx, offset.dy)

        if d >= throwRadius {
            if !atRim { atRim = true; Feedback.shared.fire(.bump, weight: 0.75, sound: false) }
            // Eight gate corners: a light click each time you sweep past one.
            let a = atan2(offset.dy, offset.dx)
            let s = Int(((a + .pi / 8) / (.pi / 4)).rounded(.down)) & 7
            if sector >= 0 && s != sector { Feedback.shared.fire(.tick, weight: 0.5, sound: false) }
            sector = s
        } else if d < throwRadius - 8 {
            atRim = false
            sector = -1
        }
        if d > 20 { outOfCentre = true }
        if d < 7 && outOfCentre {
            outOfCentre = false
            Feedback.shared.fire(.thud, weight: 0.4, sound: false)
        }
    }

    func press(_ force: Double) {
        if force > 0.05 && !pressed {
            pressed = true
            shots += 1
            flash = 1
            Feedback.shared.fire(.pop, weight: 0.9)
        } else if force < 0.02 {
            pressed = false
        }
    }

    func step(dt: Double) {
        // Clamp to the octagonal gate, then ease the stick there.
        var t = offset
        let d = hypot(t.dx, t.dy)
        if d > 0 {
            let a = atan2(t.dy, t.dx)
            let sectorAngle = Double.pi / 4
            var m = (Double(a) + .pi / 8).truncatingRemainder(dividingBy: sectorAngle)
            if m < 0 { m += sectorAngle }
            let local = m - .pi / 8
            let gate = throwRadius * CGFloat(cos(.pi / 8) / cos(local))
            if d > gate { t = CGVector(dx: t.dx / d * gate, dy: t.dy / d * gate) }
        }
        let k = CGFloat(min(1, dt * (origin == nil ? 14 : 40)))
        shown.dx += (t.dx - shown.dx) * k
        shown.dy += (t.dy - shown.dy) * k
        flash = max(0, flash - dt * 5)
    }

    func draw(_ ctx: CGContext) {
        let c = ToySpace.center
        // Gate outline.
        ctx.beginPath()
        for i in 0...8 {
            let a = Double(i) / 8 * 2 * .pi + .pi / 8
            let p = CGPoint(x: c.x + CGFloat(cos(a)) * (throwRadius + 22) / CGFloat(cos(Double.pi / 8)),
                            y: c.y + CGFloat(sin(a)) * (throwRadius + 22) / CGFloat(cos(Double.pi / 8)))
            i == 0 ? ctx.move(to: p) : ctx.addLine(to: p)
        }
        ctx.setFillColor(Palette.surface)
        ctx.setStrokeColor(Palette.line)
        ctx.setLineWidth(1.5)
        ctx.drawPath(using: .fillStroke)

        let knob = CGPoint(x: c.x + shown.dx, y: c.y + shown.dy)
        ctx.setStrokeColor(Palette.line)
        ctx.setLineWidth(10)
        ctx.setLineCap(.round)
        ctx.move(to: c); ctx.addLine(to: knob); ctx.strokePath()
        Draw.circle(ctx, knob, 24, fill: Palette.with(Palette.accent, alpha: 0.6 + 0.4 * CGFloat(flash)))
        Draw.circle(ctx, knob, 9, fill: Palette.with(Palette.ink, alpha: 0.25 + 0.75 * CGFloat(flash)))
        Draw.text("\(shots)", at: CGPoint(x: 14, y: 14), size: 10, align: .left, in: ctx)
    }
}
