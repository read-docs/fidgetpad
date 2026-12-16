import AppKit

/// Five balls on strings. Grab any ball and pull it sideways: every ball between it
/// and that end comes along, like lifting several balls of a real cradle. Let go and
/// the same number swing out the other side. Each clack is a tick that fades as the
/// energy bleeds away. Rest a finger on the pad to feel it.
final class NewtonsCradleToy: Toy {
    let id = "cradle"
    let title = "Newton's cradle"
    let hint = "Grab a ball, pull it out and let go. Pull the 2nd ball out to swing two."

    private let count = 5
    private let r: CGFloat = 17
    private let length: CGFloat = 140
    private let top: CGFloat = 228
    private var theta: [Double]
    private var omega: [Double]
    /// Balls being held, all at the same angle.
    private var grabbed = Set<Int>()
    private var grabID: Int32?
    /// The ball the finger landed on, and where, until the pull direction is known.
    private var grabBall: Int?
    private var grabStart: CGPoint?

    init() {
        theta = Array(repeating: 0, count: 5)
        omega = Array(repeating: 0, count: 5)
    }

    private func anchorX(_ i: Int) -> CGFloat { ToySpace.center.x + (CGFloat(i) - CGFloat(count - 1) / 2) * 2 * r }
    private func ballPos(_ i: Int) -> CGPoint {
        CGPoint(x: anchorX(i) + length * CGFloat(sin(theta[i])), y: top - length * CGFloat(cos(theta[i])))
    }

    func fingers(_ fingers: [Finger]) {
        if let id = grabID, let k = grabBall, let f = fingers.first(where: { $0.id == id }) {
            if grabbed.isEmpty {
                // Wait for a clear sideways pull to decide which side comes along.
                guard let start = grabStart, abs(f.p.x - start.x) > 4 else { return }
                grabbed = f.p.x < start.x ? Set(0...k) : Set(k..<count)
                Feedback.shared.fire(.bump, weight: 0.3 + 0.1 * Float(grabbed.count), sound: false)
            }
            // Held balls share one angle, set by the finger's offset from the grabbed
            // ball's anchor, and only outwards.
            let left = grabbed.contains(0)
            let s = max(-0.95, min(0.95, Double((f.p.x - anchorX(k)) / length)))
            let a = left ? min(0, asin(s)) : max(0, asin(s))
            for i in grabbed { theta[i] = a; omega[i] = 0 }
            return
        }
        if grabID != nil { grabID = nil; grabBall = nil; grabbed = []; grabStart = nil }   // let go
        // Grab whichever ball the finger lands on.
        for f in fingers {
            guard let k = (0..<count).min(by: { abs(ballPos($0).x - f.p.x) < abs(ballPos($1).x - f.p.x) }),
                  abs(f.p.x - ballPos(k).x) < r + 8, abs(f.p.y - ballPos(k).y) < 60 else { continue }
            grabID = f.id
            grabBall = k
            grabStart = f.p
            for i in 0..<count { omega[i] = 0; theta[i] = 0 }     // catching it stills the cradle
            return
        }
    }

    func step(dt: Double) {
        let g = 9.8 / 0.9                         // ω² for a ~0.9 m pendulum, feels lively
        let sub = 8
        let h = dt / Double(sub)
        var strongest = 0.0
        for _ in 0..<sub {
            for i in 0..<count where !grabbed.contains(i) {
                omega[i] += -g * sin(theta[i]) * h
                omega[i] *= exp(-0.08 * h)
                theta[i] += omega[i] * h
            }
            // Collisions between neighbours: equal masses swap velocities, minus a bit.
            for _ in 0..<count {
                for i in 0..<(count - 1) {
                    let gap = ballPos(i + 1).x - ballPos(i).x
                    let vi = omega[i] * Double(length) * cos(theta[i])
                    let vj = omega[i + 1] * Double(length) * cos(theta[i + 1])
                    if gap < 2 * r + 0.5 && vi > vj + 0.01 {
                        if grabbed.contains(i) || grabbed.contains(i + 1) { continue }
                        let e = 0.96
                        let ni = (vj * (1 + e) + vi * (1 - e)) / 2
                        let nj = (vi * (1 + e) + vj * (1 - e)) / 2
                        omega[i] = ni / (Double(length) * cos(theta[i]))
                        omega[i + 1] = nj / (Double(length) * cos(theta[i + 1]))
                        strongest = max(strongest, vi - vj)
                    }
                }
            }
        }
        // One clack per frame, however many balls passed the impulse along.
        if strongest > 25 { Feedback.shared.fire(.tick, weight: Float(min(1, strongest / 500))) }
    }

    func draw(_ ctx: CGContext) {
        ctx.setStrokeColor(Palette.line)
        ctx.setLineWidth(3)
        ctx.move(to: CGPoint(x: anchorX(0) - 60, y: top)); ctx.addLine(to: CGPoint(x: anchorX(count - 1) + 60, y: top))
        ctx.strokePath()
        ctx.setLineWidth(1)
        for i in 0..<count {
            let p = ballPos(i)
            ctx.move(to: CGPoint(x: anchorX(i), y: top)); ctx.addLine(to: p)
        }
        ctx.strokePath()
        for i in 0..<count {
            let held = grabbed.contains(i) || (grabbed.isEmpty && i == grabBall)
            Draw.circle(ctx, ballPos(i), r - 0.5, fill: held ? Palette.accent : Palette.ink)
        }
    }
}
