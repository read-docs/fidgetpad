import AppKit

/// A detented slider. Your finger's left–right position sets it; every detent clicks
/// and the ends land with a thud. Letting go snaps to the nearest detent.
final class SliderToy: Toy {
    let id = "slider"
    let title = "Slider"
    let hint = "Slide left and right. Every third step clicks harder."

    private let detents = 12
    private let x0: CGFloat = 40, x1: CGFloat = ToySpace.width - 40
    private var knob: CGFloat = 0.5          // 0…1
    private var target: CGFloat = 0.5
    private var lastDetent = 6
    private var lastGrain = 22
    private var touching = false

    func fingers(_ fingers: [Finger]) {
        guard let f = fingers.first else {
            if touching {
                touching = false
                target = (target * CGFloat(detents - 1)).rounded() / CGFloat(detents - 1)
                Feedback.shared.fire(.bump, weight: 0.5, sound: false)   // settles into the detent
            }
            return
        }
        touching = true
        // Use the middle 80% of the pad so the ends are reachable.
        target = max(0, min(1, (f.p.x - ToySpace.width * 0.1) / (ToySpace.width * 0.8)))
    }

    func step(dt: Double) {
        knob += (target - knob) * CGFloat(min(1, dt * 22))
        let pos = knob * CGFloat(detents - 1)
        // Fine grain between detents: three faint ridges per step.
        let grain = Int((pos * 4).rounded(.down))
        if grain != lastGrain {
            lastGrain = grain
            if grain % 4 != 0 { Feedback.shared.fire(.tick, weight: 0.35, sound: false) }
        }
        let d = Int(pos.rounded())
        if d != lastDetent {
            lastDetent = d
            let end = d == 0 || d == detents - 1
            let major = d % 3 == 0
            if end {
                Feedback.shared.fire(.thud, weight: 1)
            } else {
                Feedback.shared.fire(major ? .detent : .bump, weight: major ? 1 : 0.85)
            }
        }
    }

    func draw(_ ctx: CGContext) {
        let y = ToySpace.center.y
        let kx = x0 + (x1 - x0) * knob
        ctx.setLineCap(.round)
        ctx.setLineWidth(6)
        ctx.setStrokeColor(Palette.surface)
        ctx.move(to: CGPoint(x: x0, y: y)); ctx.addLine(to: CGPoint(x: x1, y: y)); ctx.strokePath()
        ctx.setStrokeColor(Palette.accent)
        ctx.move(to: CGPoint(x: x0, y: y)); ctx.addLine(to: CGPoint(x: kx, y: y)); ctx.strokePath()

        ctx.setLineWidth(1.5)
        ctx.setStrokeColor(Palette.line)
        for i in 0..<detents {
            let x = x0 + (x1 - x0) * CGFloat(i) / CGFloat(detents - 1)
            let tall: CGFloat = i % 3 == 0 ? 10 : 6
            ctx.move(to: CGPoint(x: x, y: y - 14 - tall)); ctx.addLine(to: CGPoint(x: x, y: y - 14))
        }
        ctx.strokePath()

        Draw.circle(ctx, CGPoint(x: kx, y: y), 13, fill: Palette.background)
        Draw.ring(ctx, CGPoint(x: kx, y: y), 13, color: Palette.accent, width: 2)
        Draw.text("\(lastDetent)", at: CGPoint(x: ToySpace.center.x, y: y + 52), size: 28, color: Palette.ink, weight: .light, in: ctx)
    }
}
