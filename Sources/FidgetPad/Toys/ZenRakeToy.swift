import AppKit

/// A sand garden. Your finger rakes grooves that stay; crossing a groove later is a
/// bump, so the texture is one you made. A deep press smooths the sand.
final class ZenRakeToy: Toy {
    let id = "rake"
    let title = "Zen rake"
    let hint = "Draw in the sand, then feel your lines. Deep press to smooth."

    private let cols = 105, rows = 62
    private var cell: CGFloat { ToySpace.width / CGFloat(cols) }
    /// Time each cell was raked (0 = smooth sand).
    private var grooves: [Double]
    private var last: CGPoint?
    private var inGroove = false
    private var smoothing: Double = 0       // fade-out animation after a deep press
    private var wiped = false

    init() { grooves = Array(repeating: 0, count: 105 * 62) }

    private func index(_ p: CGPoint) -> Int? {
        let c = Int(p.x / cell), r = Int(p.y / (ToySpace.height / CGFloat(rows)))
        guard c >= 0, c < cols, r >= 0, r < rows else { return nil }
        return r * cols + c
    }

    func fingers(_ fingers: [Finger]) {
        guard let f = fingers.first else { last = nil; inGroove = false; return }
        let now = CACurrentMediaTime()
        let from = last ?? f.p
        last = f.p
        // Walk the segment cell by cell so fast strokes don't skip.
        let steps = max(1, Int(from.distance(to: f.p) / (cell * 0.5)))
        for s in 1...steps {
            let t = CGFloat(s) / CGFloat(steps)
            let p = CGPoint(x: from.x + (f.p.x - from.x) * t, y: from.y + (f.p.y - from.y) * t)
            guard let i = index(p) else { continue }
            // An older groove (not the one you're drawing right now) is a ridge to feel.
            let old = grooves[i] > 0 && now - grooves[i] > 0.35
            if old && !inGroove { Feedback.shared.fire(.bump, weight: 0.6, sound: false) }
            inGroove = old
            grooves[i] = now
        }
    }

    func press(_ force: Double) {
        if force >= 1.0 && !wiped {
            wiped = true
            smoothing = 1
            Feedback.shared.fire(.thud, weight: 0.6)
        } else if force < 0.3 {
            wiped = false
        }
    }

    func step(dt: Double) {
        if smoothing > 0 {
            smoothing -= dt * 2.5
            if smoothing <= 0 { smoothing = 0; grooves = Array(repeating: 0, count: cols * rows) }
        }
    }

    func draw(_ ctx: CGContext) {
        Draw.roundRect(ctx, ToySpace.bounds, radius: 12, fill: Palette.with(Palette.ink, alpha: 0.05))
        let ch = ToySpace.height / CGFloat(rows)
        let alpha = smoothing > 0 ? CGFloat(smoothing) : 1
        if grooves.allSatisfy({ $0 == 0 }) {
            Draw.text("draw here", at: ToySpace.center, size: 12, color: Palette.with(Palette.ink, alpha: 0.18), in: ctx)
        }
        ctx.setFillColor(Palette.with(Palette.accent, alpha: 0.55 * alpha))
        for (i, t) in grooves.enumerated() where t > 0 {
            ctx.fillEllipse(in: CGRect(x: CGFloat(i % cols) * cell, y: CGFloat(i / cols) * ch, width: cell * 1.3, height: ch * 1.3))
        }
    }
}
