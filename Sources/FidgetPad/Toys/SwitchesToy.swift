import AppKit

/// A row of toggle switches. Slide to pick one, click to flip it.
final class SwitchesToy: Toy {
    let id = "switches"
    let title = "Switches"
    let hint = "Slide to pick a switch, click to flip it."

    private let count = 5
    private var on: [Bool]
    private var knob: [CGFloat]        // animated 0…1 per switch
    private var hovered: Int?
    private var pressed = false

    init() {
        on = Array(repeating: false, count: 5)
        knob = Array(repeating: 0, count: 5)
    }

    private func rect(_ i: Int) -> CGRect {
        let w: CGFloat = 44, h: CGFloat = 92, gap: CGFloat = 26
        let total = CGFloat(count) * w + CGFloat(count - 1) * gap
        return CGRect(x: (ToySpace.width - total) / 2 + CGFloat(i) * (w + gap), y: ToySpace.center.y - h / 2, width: w, height: h)
    }

    func fingers(_ fingers: [Finger]) {
        guard let f = fingers.first else { hovered = nil; return }
        let i = min(count - 1, max(0, Int(f.p.x / ToySpace.width * CGFloat(count))))
        if i != hovered {
            hovered = i
            Feedback.shared.fire(.bump, weight: 0.3, sound: false)
        }
    }

    func press(_ force: Double) {
        if force > 0.05 && !pressed {
            pressed = true
            guard let i = hovered else { return }
            on[i].toggle()
            Feedback.shared.fire(on[i] ? .pop : .bump, weight: on[i] ? 0.9 : 0.7)
        } else if force < 0.02 {
            pressed = false
        }
    }

    func step(dt: Double) {
        for i in 0..<count {
            knob[i] += ((on[i] ? 1 : 0) - knob[i]) * CGFloat(min(1, dt * 24))
        }
    }

    func draw(_ ctx: CGContext) {
        for i in 0..<count {
            let r = rect(i)
            let hot = i == hovered
            Draw.roundRect(ctx, r, radius: r.width / 2,
                           fill: Palette.with(Palette.accent, alpha: 0.08 + 0.6 * knob[i]))
            if hot {
                ctx.addPath(CGPath(roundedRect: r.insetBy(dx: -4, dy: -4), cornerWidth: r.width / 2 + 4, cornerHeight: r.width / 2 + 4, transform: nil))
                ctx.setStrokeColor(Palette.line); ctx.setLineWidth(1.5); ctx.strokePath()
            }
            let kr = r.width / 2 - 5
            let ky = r.minY + 5 + kr + (r.height - 10 - 2 * kr) * knob[i]
            Draw.circle(ctx, CGPoint(x: r.midX, y: ky), kr, fill: Palette.ink)
        }
    }
}
