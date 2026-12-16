import AppKit

/// A safe dial. Touch the dial and turn it like a knob; it only moves while you turn it.
/// Hidden combination: turn right (clockwise) to the first number, left to the second,
/// right to the third. The right number has its own, sharper click, so you crack it by
/// feel. Reversing on a wrong number starts over.
final class CombinationDialToy: Toy {
    let id = "dial"
    let title = "Safe dial"
    let hint = "Turn the dial. Feel for the sharp click: right, left, right."

    private let numbers = 40
    private var drive = CircleDrive(center: CGPoint(x: ToySpace.center.x, y: ToySpace.center.y - 8))
    private var angle: Double = 0          // dial rotation, CCW positive
    private var position: Double = 0       // continuous reading, in numbers (clockwise = up)
    private var number = 0
    private var lastDir = 0                // +1 clockwise (numbers go up), -1 counter-clockwise
    private var combo: [Int] = []
    private var stage = 0                  // how many numbers are already set
    private var openedAt: Double?
    private var resetFlash: Double = 0

    /// Directions required for each number: right, left, right.
    private let required = [1, -1, 1]

    init() { newCombo() }

    private func newCombo() {
        var c: [Int] = []
        while c.count < 3 {
            let n = Int.random(in: 0..<numbers)
            if let last = c.last, abs(n - last) < 6 { continue }
            if c.isEmpty, n < 6 || n > numbers - 6 { continue }
            c.append(n)
        }
        combo = c
        stage = 0
    }

    private var now: Double { CACurrentMediaTime() }

    func fingers(_ fingers: [Finger]) {
        guard openedAt == nil, let turn = drive.update(fingers), turn != 0 else { return }
        angle += turn
        position = -angle / (2 * .pi) * Double(numbers)
        // Hysteresis: the reading only changes once you're clearly past the half-way
        // point to the next number, so a wobbling finger can't flip-flop it.
        var steps = 0
        while position - Double(number + steps) > 0.6 { steps += 1 }
        while position - Double(number + steps) < -0.6 { steps -= 1 }
        guard steps != 0 else { return }
        let dir = steps > 0 ? 1 : -1
        for _ in 0..<abs(steps) { advance(dir) }
    }

    private func advance(_ dir: Int) {
        let from = wrapped(number)
        if lastDir != 0 && dir != lastDir && stage < 3 {
            // Reversing sets the number you stopped on, if it was the right one.
            if stage < 2 && lastDir == required[stage] && from == combo[stage] {
                stage += 1
                Feedback.shared.fire(.bump, weight: 0.6, sound: false)
            } else if stage > 0 {
                stage = 0
                resetFlash = 1
            }
        }
        number += dir
        lastDir = dir
        let n = wrapped(number)
        let isRight = dir == required[min(stage, 2)] && n == combo[min(stage, 2)]
        if isRight && stage == 2 {
            stage = 3
            openedAt = now
            Feedback.shared.fire(.detent, weight: 1)
            Feedback.shared.fire(.thud, weight: 1)
            return
        }
        // Ordinary numbers are deliberately light so the right one stands out.
        Feedback.shared.fire(isRight ? .detent : .tick, weight: isRight ? 1 : 0.3)
    }

    private func wrapped(_ n: Int) -> Int { ((n % numbers) + numbers) % numbers }

    func step(dt: Double) {
        resetFlash = max(0, resetFlash - dt * 2)
        if let t = openedAt, now - t > 2.0 {
            openedAt = nil
            newCombo()
            lastDir = 0
        }
    }

    func draw(_ ctx: CGContext) {
        let c = drive.center
        let r: CGFloat = 92
        let opened = openedAt != nil
        let shown = -Double(number) / Double(numbers) * 2 * .pi   // snap the face to whole numbers

        // Padlock on the right; the shackle lifts when it opens.
        let lift: CGFloat = opened ? 14 : 0
        ctx.setStrokeColor(opened ? Palette.accent : Palette.line)
        ctx.setLineWidth(8)
        ctx.setLineCap(.round)
        ctx.addArc(center: CGPoint(x: c.x + 150, y: c.y + 40 + lift), radius: 22, startAngle: 0, endAngle: .pi, clockwise: false)
        ctx.strokePath()
        Draw.roundRect(ctx, CGRect(x: c.x + 118, y: c.y - 10, width: 64, height: 52), radius: 10, fill: Palette.surface)

        Draw.circle(ctx, c, r, fill: Palette.surface)
        Draw.ring(ctx, c, r, color: opened ? Palette.accent : Palette.line)
        for k in 0..<numbers {
            let a = .pi / 2 + shown + Double(k) / Double(numbers) * 2 * .pi
            let major = k % 5 == 0
            let inner = r - (major ? 16 : 9)
            ctx.setStrokeColor(major ? Palette.dim : Palette.line)
            ctx.setLineWidth(major ? 2 : 1)
            ctx.move(to: CGPoint(x: c.x + cos(a) * inner, y: c.y + sin(a) * inner))
            ctx.addLine(to: CGPoint(x: c.x + cos(a) * (r - 4), y: c.y + sin(a) * (r - 4)))
            ctx.strokePath()
            if major {
                Draw.text("\(k)", at: CGPoint(x: c.x + cos(a) * (r - 28), y: c.y + sin(a) * (r - 28)), size: 9, in: ctx)
            }
        }
        ctx.beginPath()
        ctx.move(to: CGPoint(x: c.x - 6, y: c.y + r + 14))
        ctx.addLine(to: CGPoint(x: c.x + 6, y: c.y + r + 14))
        ctx.addLine(to: CGPoint(x: c.x, y: c.y + r + 3))
        ctx.closePath()
        ctx.setFillColor(Palette.accent)
        ctx.fillPath()

        Draw.text(opened ? "open" : "\(wrapped(number))", at: c, size: 22, color: Palette.ink, weight: .light, in: ctx)

        // Left side: progress dots and which way to turn next.
        let px = c.x - 150
        for i in 0..<3 {
            let fill = i < stage ? Palette.accent : Palette.with(Palette.line, alpha: 0.16 + CGFloat(resetFlash) * 0.5)
            Draw.circle(ctx, CGPoint(x: px - 16 + CGFloat(i) * 16, y: c.y + 14), 4, fill: fill)
        }
        if !opened {
            let right = required[min(stage, 2)] == 1
            Draw.text(right ? "turn right ↻" : "turn left ↺", at: CGPoint(x: px, y: c.y - 10), size: 10, in: ctx)
        }
    }
}
