import AppKit

/// Five balls on strings. Drag an end ball out sideways and let go; each clack is a
/// tick that fades as the energy bleeds away. Rest a finger on the pad to feel it.
final class NewtonsCradleToy: Toy {
    let id = "cradle"
    let title = "Newton's cradle"
    let hint = "Drag an end ball out and let go. Rest a finger to feel it."

    private let count = 5
    private let r: CGFloat = 17
    private let length: CGFloat = 140
    private let top: CGFloat = 228
    private var theta: [Double]
    private var omega: [Double]
    private var grabbed: Int?
    private var grabID: Int32?

    init() {
        theta = Array(repeating: 0, count: 5)
        omega = Array(repeating: 0, count: 5)
    }

    private func anchorX(_ i: Int) -> CGFloat { ToySpace.center.x + (CGFloat(i) - CGFloat(count - 1) / 2) * 2 * r }
    private func ballPos(_ i: Int) -> CGPoint {
        CGPoint(x: anchorX(i) + length * CGFloat(sin(theta[i])), y: top - length * CGFloat(cos(theta[i])))
    }

    func fingers(_ fingers: [Finger]) {
        if let id = grabID, let i = grabbed, let f = fingers.first(where: { $0.id == id }) {
            // Pull the end ball out along its arc, only outwards.
            let s = max(-0.95, min(0.95, Double((f.p.x - anchorX(i)) / length)))
            theta[i] = i == 0 ? min(0, asin(s)) : max(0, asin(s))
            omega[i] = 0
            return
        }
        if grabbed != nil { grabbed = nil; grabID = nil }   // let go
        // Grab an end ball if a finger lands on or beside it.
        for f in fingers {
            for i in [0, count - 1] where abs(f.p.x - ballPos(i).x) < 34 && abs(f.p.y - ballPos(i).y) < 60 {
                grabbed = i
                grabID = f.id
                for k in 0..<count { omega[k] = 0; if k != i { theta[k] = 0 } }
                return
            }
        }
    }

    func step(dt: Double) {
        let g = 9.8 / 0.9                         // ω² for a ~0.9 m pendulum, feels lively
        let sub = 8
        let h = dt / Double(sub)
        var strongest = 0.0
        for _ in 0..<sub {
            for i in 0..<count where i != grabbed {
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
                        if i == grabbed || i + 1 == grabbed { continue }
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
            Draw.circle(ctx, ballPos(i), r - 0.5, fill: i == grabbed ? Palette.accent : Palette.ink)
        }
    }
}
