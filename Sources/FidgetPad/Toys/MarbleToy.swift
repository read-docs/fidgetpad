import AppKit

/// A marble in a box. Where your finger rests is the way the box tilts; every wall
/// and peg hit lands as a knock you can feel.
final class MarbleToy: Toy {
    let id = "marble"
    let title = "Marble"
    let hint = "Hold a finger off-centre to tilt the box."

    private let box = ToySpace.bounds.insetBy(dx: 12, dy: 12)
    private let radius: CGFloat = 11
    private let pegs: [CGPoint] = [CGPoint(x: 140, y: 125), CGPoint(x: 280, y: 125), CGPoint(x: 210, y: 70), CGPoint(x: 210, y: 180)]
    private let pegR: CGFloat = 9
    private var pos = CGPoint(x: 60, y: 60)
    private var vel = CGVector.zero
    private var tilt = CGVector.zero

    func fingers(_ fingers: [Finger]) {
        guard let f = fingers.first else { tilt = .zero; return }
        let c = ToySpace.center
        tilt = CGVector(dx: (f.p.x - c.x) / (ToySpace.width / 2), dy: (f.p.y - c.y) / (ToySpace.height / 2))
    }

    func step(dt: Double) {
        let dt = CGFloat(dt)
        let g: CGFloat = 900
        vel.dx += tilt.dx * g * dt
        vel.dy += tilt.dy * g * dt
        let drag = exp(-0.6 * dt)
        vel.dx *= drag; vel.dy *= drag
        pos.x += vel.dx * dt
        pos.y += vel.dy * dt

        var impact: CGFloat = 0
        let bounce: CGFloat = 0.55
        if pos.x < box.minX + radius { pos.x = box.minX + radius; impact = max(impact, -vel.dx); vel.dx = -vel.dx * bounce }
        if pos.x > box.maxX - radius { pos.x = box.maxX - radius; impact = max(impact, vel.dx); vel.dx = -vel.dx * bounce }
        if pos.y < box.minY + radius { pos.y = box.minY + radius; impact = max(impact, -vel.dy); vel.dy = -vel.dy * bounce }
        if pos.y > box.maxY - radius { pos.y = box.maxY - radius; impact = max(impact, vel.dy); vel.dy = -vel.dy * bounce }
        for p in pegs {
            let d = pos.distance(to: p)
            let minD = radius + pegR
            guard d < minD, d > 0 else { continue }
            let n = CGVector(dx: (pos.x - p.x) / d, dy: (pos.y - p.y) / d)
            let vn = vel.dx * n.dx + vel.dy * n.dy
            if vn < 0 {
                impact = max(impact, -vn)
                vel.dx -= (1 + bounce) * vn * n.dx
                vel.dy -= (1 + bounce) * vn * n.dy
            }
            pos = CGPoint(x: p.x + n.dx * minD, y: p.y + n.dy * minD)
        }
        if impact > 35 {
            let w = Float(min(1, impact / 500))
            Feedback.shared.fire(impact > 220 ? .thud : .bump, weight: max(0.35, w))
        }
    }

    func draw(_ ctx: CGContext) {
        ctx.addPath(CGPath(roundedRect: box, cornerWidth: 14, cornerHeight: 14, transform: nil))
        ctx.setStrokeColor(Palette.line); ctx.setLineWidth(1.5); ctx.strokePath()
        for p in pegs { Draw.circle(ctx, p, pegR, fill: Palette.surface); Draw.ring(ctx, p, pegR, color: Palette.line) }
        Draw.circle(ctx, pos, radius, fill: Palette.accent)
    }
}
