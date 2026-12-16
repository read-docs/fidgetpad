import AppKit

/// A puck you drag around near two fixed magnets. The attracting one tugs the puck
/// away from your finger, ticking faster as it closes in, then snaps it on. Pull far
/// enough away to break it free. The repelling one is a soft wall of bumps.
final class MagnetsToy: Toy {
    let id = "magnets"
    let title = "Magnets"
    let hint = "Drag the puck to the right magnet. Push into the left one."

    private let attractor = CGPoint(x: ToySpace.width - 105, y: ToySpace.center.y)
    private let repeller = CGPoint(x: 80, y: ToySpace.center.y)
    private let captureRadius: CGFloat = 95
    private let snapDistance: CGFloat = 36       // centre-to-centre when stuck
    private let breakaway: CGFloat = 115         // finger distance that pulls it off
    private let repelRadius: CGFloat = 48
    private let puckR: CGFloat = 16

    private var puck = CGPoint(x: ToySpace.center.x, y: ToySpace.center.y)
    private var stuck = false
    private var tickTimer: Double = 0
    private var repelDepth: CGFloat = 0
    private var lastRepelStep = 0
    private var finger: CGPoint?

    func fingers(_ fingers: [Finger]) {
        finger = fingers.first?.p
        guard let f = finger else { return }

        if stuck {
            if f.distance(to: attractor) > breakaway {
                stuck = false
                Feedback.shared.fire(.pop, weight: 0.9)
            } else {
                return
            }
        }

        var p = f
        // Attraction: inside the capture radius the puck is dragged off the finger.
        let d = f.distance(to: attractor)
        if d < captureRadius {
            let k = pow((captureRadius - d) / captureRadius, 1.6)
            p = CGPoint(x: f.x + (attractor.x - f.x) * k, y: f.y + (attractor.y - f.y) * k)
            if p.distance(to: attractor) < snapDistance + 6 {
                stuck = true
                Feedback.shared.fire(.thud, weight: 1)
                Feedback.shared.fire(.detent, weight: 1, sound: false)
            }
        }
        // Repulsion: the puck can't get inside the repel radius; pushing deeper bumps.
        let r = p.distance(to: repeller)
        let minR = repelRadius + puckR
        if r < minR {
            let n = CGVector(dx: (p.x - repeller.x) / max(r, 1), dy: (p.y - repeller.y) / max(r, 1))
            repelDepth = minR - r
            p = CGPoint(x: repeller.x + n.dx * minR, y: repeller.y + n.dy * minR)
            let s = Int(repelDepth / 9)
            if s > lastRepelStep { Feedback.shared.fire(.bump, weight: Float(min(1, 0.35 + Double(s) * 0.12)), sound: false) }
            lastRepelStep = s
        } else {
            repelDepth = 0
            lastRepelStep = 0
        }
        puck = p
    }

    func step(dt: Double) {
        if stuck {
            let ang = atan2(puck.y - attractor.y, puck.x - attractor.x)
            let target = CGPoint(x: attractor.x + cos(ang) * snapDistance, y: attractor.y + sin(ang) * snapDistance)
            puck.x += (target.x - puck.x) * CGFloat(min(1, dt * 30))
            puck.y += (target.y - puck.y) * CGFloat(min(1, dt * 30))
            return
        }
        // Ticks speed up as the puck closes in on the magnet.
        let d = puck.distance(to: attractor)
        guard finger != nil, d < captureRadius + 30 else { tickTimer = 0; return }
        tickTimer -= dt
        if tickTimer <= 0 {
            let closeness = Double(max(0, 1 - (d - snapDistance) / (captureRadius + 30 - snapDistance)))
            Feedback.shared.fire(.tick, weight: Float(0.3 + 0.5 * closeness), sound: false)
            tickTimer = 0.25 - 0.21 * closeness
        }
    }

    func draw(_ ctx: CGContext) {
        // Field hints.
        Draw.ring(ctx, attractor, captureRadius, color: Palette.with(Palette.accent, alpha: 0.12), width: 1)
        Draw.ring(ctx, repeller, repelRadius + puckR, color: Palette.with(Palette.line, alpha: 0.1), width: 1)
        Draw.circle(ctx, attractor, 20, fill: Palette.with(Palette.accent, alpha: stuck ? 0.9 : 0.5))
        Draw.text("+", at: attractor, size: 16, color: Palette.background, weight: .bold, in: ctx)
        Draw.circle(ctx, repeller, repelRadius, fill: Palette.surface)
        Draw.ring(ctx, repeller, repelRadius, color: Palette.with(Palette.line, alpha: 0.4 + min(0.6, repelDepth / 40)))
        Draw.text("–", at: repeller, size: 18, color: Palette.dim, weight: .bold, in: ctx)
        Draw.circle(ctx, puck, puckR, fill: Palette.ink)
    }
}
