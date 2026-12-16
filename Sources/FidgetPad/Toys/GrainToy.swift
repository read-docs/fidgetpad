import AppKit

/// A texture plate the size of the trackpad. Slide a finger to feel the surface.
/// Click to change material.
final class GrainToy: Toy {
    let id = "grain"
    let title = "Grain"
    let hint = "Slide to feel it. Click for another material."

    private enum Material: Int, CaseIterable {
        case ridges, gravel, waffle, silk
        var name: String { ["Ridges", "Gravel", "Waffle", "Silk"][rawValue] }
    }

    private var material = Material.ridges
    private var grains: [(p: CGPoint, r: CGFloat)] = []
    private var last: CGPoint?
    private var lastTime: Double = 0
    private var inside = Set<Int>()
    private var flashes: [(p: CGPoint, age: Double)] = []
    private var pressed = false

    init() {
        var rng = SplitMix(seed: 7)
        grains = (0..<220).map { _ in
            (CGPoint(x: rng.nextUnit() * Double(ToySpace.width), y: rng.nextUnit() * Double(ToySpace.height)),
             CGFloat(1.5 + pow(rng.nextUnit(), 2) * 4.5))
        }
    }

    func press(_ force: Double) {
        if force > 0.05 && !pressed {
            pressed = true
            material = Material(rawValue: (material.rawValue + 1) % Material.allCases.count)!
            inside.removeAll()
        } else if force < 0.02 {
            pressed = false
        }
    }

    func fingers(_ fingers: [Finger]) {
        guard let f = fingers.first else { last = nil; inside.removeAll(); return }
        let t = CACurrentMediaTime()
        defer { last = f.p; lastTime = t }
        guard let a = last else { return }
        let p = f.p
        let speed = Double(a.distance(to: p)) / max(1.0 / 240, t - lastTime)   // units per second
        let w = Float(min(1, 0.4 + speed / 700))
        let W = ToySpace.width, H = ToySpace.height

        func crossed(_ a: CGFloat, _ b: CGFloat, every s: CGFloat) -> Bool { floor(a / s) != floor(b / s) }
        switch material {
        case .ridges:
            if crossed(a.x, p.x, every: W / 14) { hit(.bump, w, p) }
        case .waffle:
            if crossed(a.x, p.x, every: W / 10) || crossed(a.y, p.y, every: H / 6) { hit(.tick, w, p) }
        case .silk:
            if crossed(a.x, p.x, every: W / 48) { hit(.tick, w * 0.45, p, sound: false) }
        case .gravel:
            for (i, g) in grains.enumerated() {
                if distToSegment(g.p, a, p) < g.r + 2 {
                    if inside.insert(i).inserted { hit(g.r > 4 ? .bump : .tick, min(1, w * Float(0.4 + g.r / 8)), g.p) }
                } else {
                    inside.remove(i)
                }
            }
        }
    }

    private func hit(_ e: HapticEvent, _ w: Float, _ p: CGPoint, sound: Bool = true) {
        Feedback.shared.fire(e, weight: w, sound: sound)
        flashes.append((p, 0))
    }

    private func distToSegment(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let ab = CGPoint(x: b.x - a.x, y: b.y - a.y)
        let len2 = ab.x * ab.x + ab.y * ab.y
        let t = len2 > 0 ? max(0, min(1, ((p.x - a.x) * ab.x + (p.y - a.y) * ab.y) / len2)) : 0
        return p.distance(to: CGPoint(x: a.x + ab.x * t, y: a.y + ab.y * t))
    }

    func step(dt: Double) {
        flashes = flashes.compactMap { $0.age + dt > 0.3 ? nil : ($0.p, $0.age + dt) }
    }

    func draw(_ ctx: CGContext) {
        let W = ToySpace.width, H = ToySpace.height
        ctx.setStrokeColor(Palette.line)
        func vlines(_ n: Int, width: CGFloat) {
            ctx.setLineWidth(width)
            for i in 1..<n { let x = W * CGFloat(i) / CGFloat(n); ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x, y: H)) }
            ctx.strokePath()
        }
        switch material {
        case .ridges: vlines(14, width: 2)
        case .silk:
            ctx.setStrokeColor(Palette.with(Palette.line, alpha: 0.08)); vlines(48, width: 1)
        case .waffle:
            vlines(10, width: 1.5)
            for j in 1..<6 { let y = H * CGFloat(j) / 6; ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: W, y: y)) }
            ctx.strokePath()
        case .gravel:
            for (i, g) in grains.enumerated() {
                Draw.circle(ctx, g.p, g.r, fill: inside.contains(i) ? Palette.accent : Palette.line)
            }
        }
        for f in flashes {
            Draw.ring(ctx, f.p, 4 + CGFloat(f.age) * 50, color: Palette.with(Palette.accent, alpha: CGFloat(1 - f.age / 0.3)))
        }
        Draw.text(material.name, at: CGPoint(x: 14, y: 14), size: 10, align: .left, in: ctx)
    }
}
