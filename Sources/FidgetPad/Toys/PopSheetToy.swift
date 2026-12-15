import AppKit

/// A sheet of bubbles. Glide over one to feel its rim, click to pop it.
final class PopSheetToy: Toy {
    let id = "popsheet"
    let title = "Pop sheet"
    let symbol = "circle.grid.3x3.fill"
    let hint = "Glide over a bubble to feel it. Click to pop."

    private struct Bubble {
        var popped = false
        var popTime: Double = 0
        var wobble: Double = 0      // 0…1 hover squish
        var grow: Double = 1        // 0…1 refill animation
        var tint: Int
    }

    private let cols = 6, rows = 4
    private var bubbles: [Bubble]
    private var hovered: Int?
    private var refillAt: Double?
    private var poppedCount = 0
    private var particles: [(p: CGPoint, v: CGVector, life: Double)] = []

    init() {
        bubbles = (0..<(6 * 4)).map { Bubble(tint: $0 % 3) }
    }

    private var now: Double { CACurrentMediaTime() }

    private func layout(_ size: CGSize) -> (origin: CGPoint, cell: CGFloat) {
        let cell = min((size.width - 40) / CGFloat(cols), (size.height - 60) / CGFloat(rows))
        let w = cell * CGFloat(cols), h = cell * CGFloat(rows)
        return (CGPoint(x: (size.width - w) / 2, y: (size.height - h) / 2 + 6), cell)
    }

    private func index(at p: CGPoint, size: CGSize) -> Int? {
        let (o, cell) = layout(size)
        let cx = Int(floor((p.x - o.x) / cell)), cy = Int(floor((p.y - o.y) / cell))
        guard cx >= 0, cx < cols, cy >= 0, cy < rows else { return nil }
        let center = CGPoint(x: o.x + (CGFloat(cx) + 0.5) * cell, y: o.y + (CGFloat(cy) + 0.5) * cell)
        guard hypot(p.x - center.x, p.y - center.y) < cell * 0.44 else { return nil }
        return cy * cols + cx
    }

    func mouseMoved(_ p: CGPoint?, size: CGSize) {
        let i = p.flatMap { index(at: $0, size: size) }
        if i != hovered, let i, !bubbles[i].popped, bubbles[i].grow > 0.9 {
            bubbles[i].wobble = 1
            Feedback.shared.fire(.bump, weight: 0.35, sound: false)
        }
        hovered = i
    }

    func mouseDragged(_ p: CGPoint, size: CGSize) {
        // Dragging with the button held pops everything you sweep across.
        let before = hovered
        mouseMoved(p, size: size)
        if let i = hovered, i != before { pop(i, size: size) }
    }

    func mouseDown(_ p: CGPoint, size: CGSize) {
        hovered = index(at: p, size: size)
        if let i = hovered { pop(i, size: size) }
    }

    private func pop(_ i: Int, size: CGSize) {
        guard !bubbles[i].popped, bubbles[i].grow > 0.9 else { return }
        bubbles[i].popped = true
        bubbles[i].popTime = now
        poppedCount += 1
        Feedback.shared.fire(.pop, weight: Float.random(in: 0.8...1))
        let (o, cell) = layout(size)
        let c = CGPoint(x: o.x + (CGFloat(i % cols) + 0.5) * cell, y: o.y + (CGFloat(i / cols) + 0.5) * cell)
        for _ in 0..<10 {
            let a = Double.random(in: 0..<(2 * .pi)), s = Double.random(in: 60...160)
            particles.append((c, CGVector(dx: cos(a) * s, dy: sin(a) * s), 1))
        }
        if bubbles.allSatisfy(\.popped) { refillAt = now + 0.7 }
    }

    func step(dt: Double, size: CGSize) {
        for i in bubbles.indices {
            bubbles[i].wobble = max(0, bubbles[i].wobble - dt * 4)
            if bubbles[i].grow < 1 { bubbles[i].grow = min(1, bubbles[i].grow + dt * 3.5) }
        }
        particles = particles.compactMap { p in
            let life = p.life - dt * 2.8
            guard life > 0 else { return nil }
            return (CGPoint(x: p.p.x + p.v.dx * dt, y: p.p.y + p.v.dy * dt),
                    CGVector(dx: p.v.dx * 0.92, dy: p.v.dy * 0.92 - 200 * dt), life)
        }
        if let t = refillAt, now >= t {
            refillAt = nil
            // Refill row by row from the bottom, with a ripple of soft ticks.
            for r in 0..<rows {
                DispatchQueue.main.asyncAfter(deadline: .now() + Double(r) * 0.09) { [self] in
                    for c in 0..<cols {
                        let i = r * cols + c
                        bubbles[i] = Bubble(grow: 0, tint: Int.random(in: 0..<3))
                    }
                    Feedback.shared.fire(.tick, weight: 0.6)
                }
            }
        }
    }

    func draw(_ ctx: CGContext, size: CGSize) {
        let (o, cell) = layout(size)
        // Backing sheet.
        let sheet = CGRect(x: o.x - 10, y: o.y - 10, width: cell * CGFloat(cols) + 20, height: cell * CGFloat(rows) + 20)
        ctx.setFillColor(Palette.plateHi)
        ctx.addPath(CGPath(roundedRect: sheet, cornerWidth: 16, cornerHeight: 16, transform: nil))
        ctx.fillPath()

        let tints = [Palette.mint, Palette.coral, Palette.butter]
        for (i, b) in bubbles.enumerated() {
            let c = CGPoint(x: o.x + (CGFloat(i % cols) + 0.5) * cell, y: o.y + (CGFloat(i / cols) + 0.5) * cell)
            let base = cell * 0.38
            if b.popped {
                // Flattened film where the bubble was.
                let t = min(1, (now - b.popTime) * 6)
                let r = base * (0.75 + 0.1 * (1 - t))
                ctx.setStrokeColor(Palette.with(Palette.ink, alpha: 0.18))
                ctx.setLineWidth(1.5)
                ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r * 0.92, width: 2 * r, height: 2 * r * 0.92))
                continue
            }
            let squish = sin(b.wobble * .pi * 3) * b.wobble * 0.08
            let grow = easeOutBack(b.grow)
            let rx = base * grow * (1 + squish), ry = base * grow * (1 - squish)
            let rect = CGRect(x: c.x - rx, y: c.y - ry, width: 2 * rx, height: 2 * ry)
            let tint = tints[b.tint]
            ctx.saveGState()
            ctx.addEllipse(in: rect)
            ctx.clip()
            let colors = [Palette.with(tint, alpha: i == hovered ? 0.95 : 0.75), Palette.with(tint, alpha: 0.25)] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            ctx.drawRadialGradient(g, startCenter: CGPoint(x: c.x - rx * 0.35, y: c.y + ry * 0.35), startRadius: 0,
                                   endCenter: c, endRadius: max(rx, ry), options: [.drawsAfterEndLocation])
            ctx.restoreGState()
            // Specular glint.
            ctx.setFillColor(Palette.with(.white, alpha: 0.55))
            ctx.fillEllipse(in: CGRect(x: c.x - rx * 0.5, y: c.y + ry * 0.25, width: rx * 0.32, height: ry * 0.22))
        }

        for p in particles {
            ctx.setFillColor(Palette.with(Palette.ink, alpha: CGFloat(p.life) * 0.8))
            ctx.fillEllipse(in: CGRect(x: p.p.x - 1.5, y: p.p.y - 1.5, width: 3, height: 3))
        }
        TextDraw.draw("\(poppedCount) popped", at: CGPoint(x: size.width / 2, y: 18), size: 11, color: Palette.dim, in: ctx)
    }

    private func easeOutBack(_ t: Double) -> CGFloat {
        let c1 = 1.70158, c3 = c1 + 1
        return CGFloat(1 + c3 * pow(t - 1, 3) + c1 * pow(t - 1, 2))
    }
}
