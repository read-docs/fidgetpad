import AppKit

/// A sheet of bubbles. Slide onto one to feel its edge; press hard to pop it.
/// The force needed is the "Pop force" setting (default: a Force Touch deep press).
final class PopSheetToy: Toy {
    let id = "popsheet"
    let title = "Pop sheet"
    let hint = "Press hard on a bubble to pop it."

    private struct Bubble { var popped = false; var grow: Double = 1; var hoverWobble: Double = 0 }
    private let cols = 7, rows = 4
    private var bubbles: [Bubble]
    private var hovered: Int?
    private var force: Double = 0
    private var tensionTicked = false
    private var refillAt: Double?
    private var count = 0

    init() { bubbles = Array(repeating: Bubble(), count: 7 * 4) }

    private var threshold: Double { Settings.shared.popForce }
    private var cell: CGFloat { min((ToySpace.width - 40) / CGFloat(cols), (ToySpace.height - 50) / CGFloat(rows)) }
    private var origin: CGPoint {
        CGPoint(x: (ToySpace.width - cell * CGFloat(cols)) / 2, y: (ToySpace.height - cell * CGFloat(rows)) / 2 + 6)
    }
    private func center(_ i: Int) -> CGPoint {
        CGPoint(x: origin.x + (CGFloat(i % cols) + 0.5) * cell, y: origin.y + (CGFloat(i / cols) + 0.5) * cell)
    }

    func fingers(_ fingers: [Finger]) {
        guard let f = fingers.first else { hovered = nil; return }
        // Nearest bubble, so there are no dead zones between them.
        let i = bubbles.indices.min { center($0).distance(to: f.p) < center($1).distance(to: f.p) }
        guard let i, center(i).distance(to: f.p) < cell * 0.7 else { hovered = nil; return }
        if i != hovered {
            hovered = i
            tensionTicked = false
            if !bubbles[i].popped, bubbles[i].grow > 0.9 {
                bubbles[i].hoverWobble = 1
                Feedback.shared.fire(.bump, weight: 0.3, sound: false)
                // Still pressing hard while sliding: pop as you sweep.
                if force >= threshold { pop(i) }
            }
        }
    }

    func press(_ force: Double) {
        self.force = force
        guard let i = hovered, !bubbles[i].popped else {
            if force < 0.05 { tensionTicked = false }
            return
        }
        // A faint tick halfway there, so you know to push harder.
        if !tensionTicked && force >= threshold * 0.5 && force < threshold {
            tensionTicked = true
            Feedback.shared.fire(.tick, weight: 0.4, sound: false)
        }
        if force >= threshold { pop(i) }
        if force < 0.05 { tensionTicked = false }
    }

    private func pop(_ i: Int) {
        guard !bubbles[i].popped, bubbles[i].grow > 0.9 else { return }
        bubbles[i].popped = true
        count += 1
        Feedback.shared.fire(.pop, weight: Float.random(in: 0.85...1))
        if bubbles.allSatisfy(\.popped) { refillAt = CACurrentMediaTime() + 0.6 }
    }

    func step(dt: Double) {
        for i in bubbles.indices {
            bubbles[i].hoverWobble = max(0, bubbles[i].hoverWobble - dt * 5)
            if bubbles[i].grow < 1 { bubbles[i].grow = min(1, bubbles[i].grow + dt * 4) }
        }
        if let t = refillAt, CACurrentMediaTime() >= t {
            refillAt = nil
            for r in 0..<rows {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(r) * 0.08) { [self] in
                    for c in 0..<cols { bubbles[r * cols + c] = Bubble(grow: 0) }
                    Feedback.shared.fire(.tick, weight: 0.6)
                }
            }
        }
    }

    func draw(_ ctx: CGContext) {
        let base = cell * 0.4
        for (i, b) in bubbles.enumerated() {
            let c = center(i)
            if b.popped {
                Draw.ring(ctx, c, base * 0.7, color: Palette.with(Palette.line, alpha: 0.08), width: 1)
                continue
            }
            let isHover = i == hovered
            let squeeze = isHover ? min(1, force / threshold) : 0
            let r = base * CGFloat(b.grow) * CGFloat(1 - 0.22 * squeeze + 0.06 * sin(b.hoverWobble * 9) * b.hoverWobble)
            Draw.circle(ctx, c, r, fill: isHover ? Palette.with(Palette.accent, alpha: 0.25 + 0.6 * squeeze) : Palette.surface)
            Draw.ring(ctx, c, r, color: isHover ? Palette.accent : Palette.line)
        }
        Draw.text("\(count)", at: CGPoint(x: 14, y: 14), size: 10, align: .left, in: ctx)
    }
}
