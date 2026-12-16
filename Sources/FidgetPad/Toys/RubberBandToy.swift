import AppKit

/// A rubber band between two fingers. It creaks faster the further you stretch it.
/// Lift one finger and it snaps; stretch it too far and it breaks.
final class RubberBandToy: Toy {
    let id = "band"
    let title = "Rubber band"
    let hint = "Two fingers to stretch. Lift one to snap it."

    private let restLength: CGFloat = 70
    private let breakLength: CGFloat = 330
    private var a = CGPoint(x: ToySpace.center.x - 35, y: ToySpace.center.y)
    private var b = CGPoint(x: ToySpace.center.x + 35, y: ToySpace.center.y)
    private var held = false
    private var tension: CGFloat = 0
    private var creakTimer: Double = 0
    private var wobble: CGFloat = 0           // sideways bow of a released band
    private var wobbleVel: CGFloat = 0
    private var broken: Double?               // time it broke
    private var vel = CGVector.zero           // flight after a snap
    private var lastStretchMark: CGFloat = 0  // length at the last stretch tick
    private var warned = false

    func fingers(_ fingers: [Finger]) {
        guard broken == nil else { return }
        if fingers.count >= 2 {
            a = fingers[0].p
            b = fingers[1].p
            let length = a.distance(to: b)
            if !held {
                held = true
                lastStretchMark = length
                warned = false
                Feedback.shared.fire(.bump, weight: 0.5, sound: false)
            }
            tension = max(0, length - restLength)
            stretchFeedback(length)
            if length > breakLength { snapBroken() }
        } else if held {
            release(towards: fingers.first?.p)
        }
    }

    /// Stiffness you can feel: every few points of stretch is a tick, the spacing
    /// shrinks and the pulses get heavier as tension builds, and there's a warning
    /// click just before it breaks. Letting it shorten gives softer ticks.
    private func stretchFeedback(_ length: CGFloat) {
        let t = min(1, tension / (breakLength - restLength))
        let spacing = max(3, 16 - 13 * t)
        let delta = length - lastStretchMark
        if abs(delta) >= spacing {
            lastStretchMark = length
            if delta > 0 {
                let event: HapticEvent = t > 0.55 ? .bump : .tick
                Feedback.shared.fire(event, weight: Float(0.5 + 0.5 * t), sound: false)
            } else {
                Feedback.shared.fire(.tick, weight: Float(0.3 + 0.3 * t), sound: false)
            }
        }
        if t > 0.85 && !warned {
            warned = true
            Feedback.shared.fire(.detent, weight: 1, sound: false)
        } else if t < 0.75 {
            warned = false
        }
    }

    private func release(towards anchor: CGPoint?) {
        held = false
        let w = Float(min(1, tension / (breakLength - restLength)))
        if tension > 8 {
            Feedback.shared.fire(.pop, weight: max(0.5, w))
            if w > 0.5 { Feedback.shared.fire(.thud, weight: w, sound: false) }
        }
        // The band flies a little and wobbles; the stretch becomes the wobble.
        wobbleVel = tension * 6
        let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        let dir = anchor.map { CGVector(dx: mid.x - $0.x, dy: mid.y - $0.y) } ?? .zero
        let len = max(1, hypot(dir.dx, dir.dy))
        vel = CGVector(dx: dir.dx / len * tension * 2, dy: dir.dy / len * tension * 2)
        tension = 0
    }

    private func snapBroken() {
        held = false
        broken = CACurrentMediaTime()
        tension = 0
        Feedback.shared.fire(.thud, weight: 1)
    }

    func step(dt: Double) {
        let dt = CGFloat(dt)
        if let t = broken {
            if CACurrentMediaTime() - t > 0.7 {
                broken = nil
                a = CGPoint(x: ToySpace.center.x - 35, y: ToySpace.center.y)
                b = CGPoint(x: ToySpace.center.x + 35, y: ToySpace.center.y)
                wobble = 0; wobbleVel = 0; vel = .zero
                Feedback.shared.fire(.bump, weight: 0.5)
            }
            return
        }
        if held {
            // Holding it stretched: a creak whose interval shrinks as tension rises.
            creakTimer -= Double(dt)
            if tension > 20 && creakTimer <= 0 {
                let t = Double(tension / (breakLength - restLength))
                Feedback.shared.fire(t > 0.6 ? .bump : .tick, weight: Float(0.45 + 0.55 * t), sound: false)
                creakTimer = 0.28 - 0.24 * t
            }
            wobble = 0; wobbleVel = 0
            return
        }
        // Relaxed: contract to rest length around the midpoint, drift, and wobble out.
        let inner = ToySpace.bounds.insetBy(dx: 50, dy: 20)
        var mid = CGPoint(x: (a.x + b.x) / 2 + vel.dx * dt, y: (a.y + b.y) / 2 + vel.dy * dt)
        if !inner.contains(mid) {
            mid = CGPoint(x: min(max(mid.x, inner.minX), inner.maxX), y: min(max(mid.y, inner.minY), inner.maxY))
            vel = .zero
        }
        vel.dx *= exp(-4 * dt); vel.dy *= exp(-4 * dt)
        let half = max(restLength / 2, a.distance(to: b) / 2 * exp(-10 * dt))
        let ang = atan2(b.y - a.y, b.x - a.x)
        a = CGPoint(x: mid.x - cos(ang) * half, y: mid.y - sin(ang) * half)
        b = CGPoint(x: mid.x + cos(ang) * half, y: mid.y + sin(ang) * half)
        wobbleVel += -wobble * 400 * dt
        wobbleVel *= exp(-5 * dt)
        wobble += wobbleVel * dt
    }

    func draw(_ ctx: CGContext) {
        if broken != nil {
            // Two short frayed ends.
            ctx.setStrokeColor(Palette.with(Palette.accent, alpha: 0.5))
            ctx.setLineWidth(3)
            ctx.setLineCap(.round)
            let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            ctx.move(to: a); ctx.addLine(to: CGPoint(x: a.x + (mid.x - a.x) * 0.3, y: a.y + (mid.y - a.y) * 0.3))
            ctx.move(to: b); ctx.addLine(to: CGPoint(x: b.x + (mid.x - b.x) * 0.3, y: b.y + (mid.y - b.y) * 0.3))
            ctx.strokePath()
            return
        }
        let stretch = min(1, tension / (breakLength - restLength))
        let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        let ang = atan2(b.y - a.y, b.x - a.x)
        let ctrl = CGPoint(x: mid.x - sin(ang) * wobble, y: mid.y + cos(ang) * wobble)
        ctx.setLineCap(.round)
        ctx.setLineWidth(8 - 5.5 * stretch)       // thinner as it stretches
        ctx.setStrokeColor(Palette.with(Palette.accent, alpha: 0.55 + 0.45 * stretch))
        ctx.move(to: a)
        ctx.addQuadCurve(to: b, control: ctrl)
        ctx.strokePath()
        if held {
            Draw.ring(ctx, a, 10, color: Palette.line)
            Draw.ring(ctx, b, 10, color: Palette.line)
        }
    }
}
