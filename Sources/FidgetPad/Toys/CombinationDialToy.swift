import AppKit

/// A safe dial. Circle a finger to turn it; it only moves while you drive it.
/// Hidden combination: turn right to the first number, left to the second, right to
/// the third and hold. The right number has a different detent, so you crack it by feel.
final class CombinationDialToy: Toy {
    let id = "dial"
    let title = "Safe dial"
    let hint = "Circle to turn. Right, left, right: feel for the different click."

    private let numbers = 40
    private var drive = CircleDrive()
    private var angle: Double = 0          // dial rotation, CCW positive
    private var number = 0
    private var lastDir = 0                // +1 clockwise (numbers go up), -1 counter-clockwise
    private var lastChange: Double = 0
    private var combo: [Int] = []
    private var stage = 0                  // how many numbers are already set
    private var openedAt: Double?

    /// Directions required for each number: right, left, right.
    private let required = [1, -1, 1]

    init() { newCombo() }

    private func newCombo() {
        var c: [Int] = []
        while c.count < 3 {
            let n = Int.random(in: 0..<numbers)
            if let last = c.last, abs(n - last) < 5 { continue }
            if c.isEmpty, n < 5 || n > numbers - 5 { continue }
            c.append(n)
        }
        combo = c
        stage = 0
    }

    private var now: Double { CACurrentMediaTime() }

    func fingers(_ fingers: [Finger]) {
        guard openedAt == nil, let turn = drive.update(fingers), turn != 0 else { return }
        angle += turn
        let n = ((Int((-angle / (2 * .pi) * Double(numbers)).rounded()) % numbers) + numbers) % numbers
        guard n != number else { return }
        // Direction of travel in "number" space, handling wrap-around.
        var delta = n - number
        if delta > numbers / 2 { delta -= numbers }
        if delta < -numbers / 2 { delta += numbers }
        let dir = delta > 0 ? 1 : -1

        if lastDir != 0 && dir != lastDir {
            // A reversal sets the number you stopped on (for the first two numbers).
            if stage < 2 && lastDir == required[stage] && number == combo[stage] {
                stage += 1
            } else {
                stage = 0
            }
        }
        number = n
        lastDir = dir
        lastChange = now
        let isRight = stage < 3 && dir == required[stage] && n == combo[stage]
        Feedback.shared.fire(isRight ? .detent : .tick, weight: isRight ? 1 : 0.55, sound: true)
    }

    func step(dt: Double) {
        if let t = openedAt {
            if now - t > 1.8 { openedAt = nil; newCombo(); angle = 0; number = 0; lastDir = 0 }
            return
        }
        // Third number: land on it turning right and hold still.
        if stage == 2 && number == combo[2] && lastDir == 1 && now - lastChange > 0.5 {
            stage = 3
            openedAt = now
            Feedback.shared.fire(.thud, weight: 1)
        }
    }

    func draw(_ ctx: CGContext) {
        let c = CGPoint(x: ToySpace.center.x, y: ToySpace.center.y - 8)
        let r: CGFloat = 92
        let opened = openedAt != nil

        // Shackle above the dial lifts when it opens.
        let lift: CGFloat = opened ? 14 : 0
        ctx.setStrokeColor(opened ? Palette.accent : Palette.line)
        ctx.setLineWidth(8)
        ctx.setLineCap(.round)
        ctx.addArc(center: CGPoint(x: c.x + 150, y: c.y + 40 + lift), radius: 22, startAngle: 0, endAngle: .pi, clockwise: false)
        ctx.strokePath()
        Draw.roundRect(ctx, CGRect(x: c.x + 118, y: c.y - 10, width: 64, height: 52), radius: 10, fill: Palette.surface)

        Draw.circle(ctx, c, r, fill: Palette.surface)
        Draw.ring(ctx, c, r, color: opened ? Palette.accent : Palette.line)
        // Ticks and numbers rotate with the dial. Number k sits at angle so that it's at
        // the top mark when the dial reads k.
        for k in 0..<numbers {
            let a = .pi / 2 + angle + Double(k) / Double(numbers) * 2 * .pi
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
        // Fixed index mark.
        ctx.beginPath()
        ctx.move(to: CGPoint(x: c.x - 6, y: c.y + r + 14))
        ctx.addLine(to: CGPoint(x: c.x + 6, y: c.y + r + 14))
        ctx.addLine(to: CGPoint(x: c.x, y: c.y + r + 3))
        ctx.closePath()
        ctx.setFillColor(Palette.accent)
        ctx.fillPath()

        Draw.text(opened ? "open" : "\(number)", at: c, size: 22, color: Palette.ink, weight: .light, in: ctx)
        // Progress: one dot per number set.
        for i in 0..<3 {
            Draw.circle(ctx, CGPoint(x: c.x - 150 + CGFloat(i) * 16, y: c.y), 4,
                        fill: i < stage ? Palette.accent : Palette.line)
        }
    }
}
