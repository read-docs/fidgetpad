import AppKit

/// A texture plate. The whole trackpad maps onto the plate, so sliding a finger lets
/// you feel the surface: each ridge or grain under the finger is a haptic bump.
final class GrainToy: Toy {
    let id = "grain"
    let title = "Grain"
    let symbol = "square.grid.4x3.fill"
    let hint = "Slide a finger across the trackpad to feel the surface."

    enum Material: Int, CaseIterable {
        case ridges, gravel, waffle, silk
        var name: String { ["Ridges", "Gravel", "Waffle", "Silk"][rawValue] }
    }

    private var material: Material = .ridges
    private var grains: [(x: Double, y: Double, r: Double)] = []
    private var finger: CGPoint?             // normalized 0…1 plate coordinates
    private var lastFinger: CGPoint?
    private var lastFingerTime: Double = 0
    private var lastTouchFrame: Double = -10
    private var insideGrains = Set<Int>()
    private var trail: [(p: CGPoint, age: Double)] = []
    private var ripples: [(p: CGPoint, age: Double, strength: Double)] = []

    private var now: Double { CACurrentMediaTime() }
    private let aspect = 1.68                // matches a MacBook trackpad

    init() {
        var rng = SplitMix(seed: 7)
        grains = (0..<240).map { _ in
            (rng.nextUnit(), rng.nextUnit(), 0.006 + pow(rng.nextUnit(), 2) * 0.018)
        }
    }

    // MARK: Layout

    private func plateRect(_ size: CGSize) -> CGRect {
        let w = min(size.width - 32, (size.height - 70) * aspect)
        let h = w / aspect
        return CGRect(x: (size.width - w) / 2, y: 48 + (size.height - 58 - h) / 2, width: w, height: h)
    }

    private func chipRects(_ size: CGSize) -> [CGRect] {
        let n = Material.allCases.count
        let w: CGFloat = 72, gap: CGFloat = 6
        let total = CGFloat(n) * w + CGFloat(n - 1) * gap
        return (0..<n).map { CGRect(x: (size.width - total) / 2 + CGFloat($0) * (w + gap), y: 10, width: w, height: 24) }
    }

    // MARK: Input

    func touches(_ touches: [Touch], size: CGSize) {
        guard let t = touches.first(where: \.isTouching) else {
            if now - lastTouchFrame < 0.3 { finger = nil; lastFinger = nil; insideGrains.removeAll() }
            return
        }
        lastTouchFrame = now
        move(to: CGPoint(x: Double(t.x), y: Double(t.y)))
    }

    func mouseMoved(_ p: CGPoint?, size: CGSize) {
        // Raw touches win when they are flowing; the cursor is only a fallback.
        guard now - lastTouchFrame > 0.3 else { return }
        guard let p else { finger = nil; lastFinger = nil; return }
        let r = plateRect(size)
        guard r.contains(p) else { finger = nil; lastFinger = nil; return }
        move(to: CGPoint(x: (p.x - r.minX) / r.width, y: (p.y - r.minY) / r.height))
    }

    func mouseDragged(_ p: CGPoint, size: CGSize) { mouseMoved(p, size: size) }

    func mouseDown(_ p: CGPoint, size: CGSize) {
        for (i, r) in chipRects(size).enumerated() where r.contains(p) {
            material = Material(rawValue: i)!
            insideGrains.removeAll()
            Feedback.shared.fire(.bump, weight: 0.6)
        }
    }

    private func move(to p: CGPoint) {
        let t = now
        let p = CGPoint(x: min(1, max(0, p.x)), y: min(1, max(0, p.y)))
        defer { lastFinger = p; lastFingerTime = t; finger = p }
        trail.append((p, 0))
        guard let a = lastFinger else { return }
        let dt = max(1.0 / 240, t - lastFingerTime)
        let speed = hypot((p.x - a.x) * aspect, p.y - a.y) / dt     // plate-heights per second
        let speedWeight = Float(min(1, 0.4 + speed * 0.35))

        switch material {
        case .ridges:
            crossLines(from: a.x, to: p.x, count: 14) { fire(.bump, speedWeight, at: p) }
        case .waffle:
            var hit = false
            crossLines(from: a.x, to: p.x, count: 10) { hit = true }
            crossLines(from: a.y, to: p.y, count: 6) { hit = true }
            if hit { fire(.tick, speedWeight, at: p) }
        case .silk:
            crossLines(from: a.x, to: p.x, count: 48) { fire(.tick, speedWeight * 0.45, at: p, sound: false) }
        case .gravel:
            for (i, g) in grains.enumerated() {
                let d = distToSegment(CGPoint(x: g.x * aspect, y: g.y),
                                      CGPoint(x: a.x * aspect, y: a.y), CGPoint(x: p.x * aspect, y: p.y))
                if d < g.r {
                    if insideGrains.insert(i).inserted {
                        let big = g.r > 0.016
                        fire(big ? .bump : .tick, min(1, speedWeight * Float(0.5 + g.r * 40)), at: CGPoint(x: g.x, y: g.y))
                    }
                } else {
                    insideGrains.remove(i)
                }
            }
        }
    }

    /// Calls `hit` once if the move from `a` to `b` crossed one of `count` evenly spaced lines.
    private func crossLines(from a: Double, to b: Double, count: Int, hit: () -> Void) {
        if Int(floor(a * Double(count))) != Int(floor(b * Double(count))) { hit() }
    }

    private func fire(_ e: HapticEvent, _ w: Float, at p: CGPoint, sound: Bool = true) {
        Feedback.shared.fire(e, weight: w, sound: sound)
        ripples.append((p, 0, Double(w)))
    }

    private func distToSegment(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Double {
        let ab = CGPoint(x: b.x - a.x, y: b.y - a.y)
        let len2 = ab.x * ab.x + ab.y * ab.y
        var t = len2 > 0 ? ((p.x - a.x) * ab.x + (p.y - a.y) * ab.y) / len2 : 0
        t = max(0, min(1, t))
        return hypot(p.x - (a.x + ab.x * t), p.y - (a.y + ab.y * t))
    }

    // MARK: Frame

    func step(dt: Double, size: CGSize) {
        trail = trail.compactMap { $0.age + dt > 0.5 ? nil : ($0.p, $0.age + dt) }
        ripples = ripples.compactMap { $0.age + dt > 0.4 ? nil : ($0.p, $0.age + dt, $0.strength) }
    }

    func draw(_ ctx: CGContext, size: CGSize) {
        let r = plateRect(size)
        func toView(_ p: CGPoint) -> CGPoint { CGPoint(x: r.minX + p.x * r.width, y: r.minY + p.y * r.height) }

        ctx.saveGState()
        let plate = CGPath(roundedRect: r, cornerWidth: 14, cornerHeight: 14, transform: nil)
        ctx.addPath(plate)
        ctx.setFillColor(Palette.plateHi)
        ctx.fillPath()
        ctx.addPath(plate)
        ctx.clip()

        ctx.setStrokeColor(Palette.with(Palette.ink, alpha: 0.22))
        switch material {
        case .ridges:
            ctx.setLineWidth(3)
            for i in 1..<14 { line(ctx, x: r.minX + r.width * CGFloat(i) / 14, r) }
        case .waffle:
            ctx.setLineWidth(2)
            for i in 1..<10 { line(ctx, x: r.minX + r.width * CGFloat(i) / 10, r) }
            for j in 1..<6 {
                let y = r.minY + r.height * CGFloat(j) / 6
                ctx.move(to: CGPoint(x: r.minX, y: y)); ctx.addLine(to: CGPoint(x: r.maxX, y: y)); ctx.strokePath()
            }
        case .silk:
            ctx.setStrokeColor(Palette.with(Palette.ink, alpha: 0.1))
            ctx.setLineWidth(1)
            for i in 1..<48 { line(ctx, x: r.minX + r.width * CGFloat(i) / 48, r) }
        case .gravel:
            for (i, g) in grains.enumerated() {
                let c = toView(CGPoint(x: g.x, y: g.y))
                let gr = CGFloat(g.r) * r.height
                ctx.setFillColor(Palette.with(insideGrains.contains(i) ? Palette.butter : Palette.ink,
                                              alpha: insideGrains.contains(i) ? 0.9 : 0.25))
                ctx.fillEllipse(in: CGRect(x: c.x - gr, y: c.y - gr, width: 2 * gr, height: 2 * gr))
            }
        }

        // Finger trail and hit ripples.
        for t in trail {
            let c = toView(t.p)
            let a = CGFloat(1 - t.age / 0.5)
            ctx.setFillColor(Palette.with(Palette.mint, alpha: a * 0.25))
            ctx.fillEllipse(in: CGRect(x: c.x - 5 * a, y: c.y - 5 * a, width: 10 * a, height: 10 * a))
        }
        for rp in ripples {
            let c = toView(rp.p)
            let k = CGFloat(rp.age / 0.4)
            let rad = 6 + 22 * k
            ctx.setStrokeColor(Palette.with(Palette.coral, alpha: (1 - k) * CGFloat(rp.strength)))
            ctx.setLineWidth(2)
            ctx.strokeEllipse(in: CGRect(x: c.x - rad, y: c.y - rad, width: 2 * rad, height: 2 * rad))
        }
        if let f = finger {
            let c = toView(f)
            ctx.setFillColor(Palette.with(Palette.mint, alpha: 0.9))
            ctx.fillEllipse(in: CGRect(x: c.x - 9, y: c.y - 9, width: 18, height: 18))
        }
        ctx.restoreGState()

        for (i, cr) in chipRects(size).enumerated() {
            let on = i == material.rawValue
            ctx.addPath(CGPath(roundedRect: cr, cornerWidth: 12, cornerHeight: 12, transform: nil))
            ctx.setFillColor(on ? Palette.with(Palette.mint, alpha: 0.9) : Palette.plateHi)
            ctx.fillPath()
            TextDraw.draw(Material(rawValue: i)!.name, at: CGPoint(x: cr.midX, y: cr.midY), size: 11,
                          color: on ? Palette.plate : Palette.ink, weight: .semibold, in: ctx)
        }
    }

    private func line(_ ctx: CGContext, x: CGFloat, _ r: CGRect) {
        ctx.move(to: CGPoint(x: x, y: r.minY))
        ctx.addLine(to: CGPoint(x: x, y: r.maxY))
        ctx.strokePath()
    }
}
