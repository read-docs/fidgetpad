import AppKit

/// A zipper. Grab the pull and drag it: every tooth is a tick, a fast pull purrs,
/// and both ends stop with a thud. It stays wherever you leave it.
final class ZipperToy: Toy {
    let id = "zipper"
    let title = "Zipper"
    let hint = "Put your finger on the pull and drag."

    private let x0: CGFloat = 30, x1: CGFloat = ToySpace.width - 30
    private let pitch: CGFloat = 5.5
    private var pull: CGFloat = 30            // starts zipped shut
    private var grabID: Int32?
    private var grabOffset: CGFloat = 0
    private var lastTooth = 0
    private var lastTime: Double = 0
    private var speed: Double = 0
    private var atEnd = true
    private var y: CGFloat { ToySpace.center.y }

    init() { lastTooth = Int(pull / pitch) }

    func fingers(_ fingers: [Finger]) {
        if let id = grabID, let f = fingers.first(where: { $0.id == id }) {
            move(to: f.p.x - grabOffset)
            return
        }
        grabID = nil
        // The pull has to be grabbed: a finger has to be on or right next to it.
        if let f = fingers.first(where: { abs($0.p.x - pull) < 26 && abs($0.p.y - y) < 60 }) {
            grabID = f.id
            grabOffset = f.p.x - pull
            Feedback.shared.fire(.bump, weight: 0.4, sound: false)
        }
    }

    private func move(to x: CGFloat) {
        let t = CACurrentMediaTime()
        let nx = max(x0, min(x1, x))
        speed = Double(abs(nx - pull)) / max(1.0 / 240, t - lastTime)
        lastTime = t
        pull = nx
        let tooth = Int(pull / pitch)
        if tooth != lastTooth {
            lastTooth = tooth
            let teethPerSecond = speed / Double(pitch)
            Feedback.shared.fire(.tick, weight: Float(max(0.3, 1 - teethPerSecond / 80)), sound: teethPerSecond < 70)
        }
        let end = pull <= x0 || pull >= x1
        if end && !atEnd { Feedback.shared.fire(.thud, weight: 0.9) }
        atEnd = end
    }

    func step(dt: Double) {}

    /// How far apart the two tapes are at x: closed to the right of the pull,
    /// spreading out to the left.
    private func gap(at x: CGFloat) -> CGFloat {
        x >= pull ? 0 : min(70, (pull - x) * 0.35)
    }

    func draw(_ ctx: CGContext) {
        // The opening.
        let open = CGMutablePath()
        open.move(to: CGPoint(x: pull, y: y))
        var x = pull
        while x >= x0 { open.addLine(to: CGPoint(x: x, y: y + gap(at: x))); x -= 4 }
        x = x0
        while x <= pull { open.addLine(to: CGPoint(x: x, y: y - gap(at: x))); x += 4 }
        open.closeSubpath()
        ctx.addPath(open)
        ctx.setFillColor(Palette.with(Palette.accent, alpha: 0.12))
        ctx.fillPath()

        // Teeth on both tapes.
        ctx.setFillColor(Palette.line)
        var i = 0
        x = x0
        while x <= x1 {
            let g = gap(at: x)
            let upper = i % 2 == 0
            let ty = upper ? y + g + 1 : y - g - 5
            ctx.fill(CGRect(x: x, y: ty, width: pitch * 0.7, height: 4))
            // Each tooth has a partner on the other tape, offset by half a pitch.
            let py = upper ? y - g - 5 : y + g + 1
            ctx.fill(CGRect(x: x + pitch / 2, y: py, width: pitch * 0.7, height: 4))
            x += pitch
            i += 1
        }

        // Pull tab.
        let grabbed = grabID != nil
        Draw.roundRect(ctx, CGRect(x: pull - 9, y: y - 34, width: 18, height: 44), radius: 7,
                       fill: grabbed ? Palette.accent : Palette.ink)
        Draw.circle(ctx, CGPoint(x: pull, y: y - 24), 3, fill: Palette.background)
    }
}
