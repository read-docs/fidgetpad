import AppKit

/// A notched wheel with momentum. Circle a finger anywhere on the trackpad to spin it:
/// the wheel follows how much your finger's direction of travel turns, so any circle,
/// big or small, drives it. Each notch passing the pawl is a tick.
final class FlywheelToy: Toy {
    let id = "flywheel"
    let title = "Flywheel"
    let hint = "Circle a finger. Rest it to brake."

    private let notches = 20
    private var angle: Double = 0
    private var omega: Double = 0
    private var pendingDrive: Double = 0
    private var grabbed = false
    private var lastInput: Double = 0
    private var lastNotch = 0
    private var kick: Double = 0

    private var trackID: Int32?
    private var lastPoint: CGPoint?
    private var lastDir: Double?

    private var now: Double { CACurrentMediaTime() }

    func fingers(_ fingers: [Finger]) {
        // One finger spins; two or more are probably a gesture, so let go.
        guard fingers.count == 1, let f = fingers.first else {
            trackID = nil; lastPoint = nil; lastDir = nil; grabbed = false
            return
        }
        if trackID != f.id { trackID = f.id; lastPoint = nil; lastDir = nil }
        grabbed = true
        guard let lp = lastPoint else { lastPoint = f.p; return }
        let dx = Double(f.p.x - lp.x), dy = Double(f.p.y - lp.y)
        guard hypot(dx, dy) > 1.6 else { return }      // wait for a real step; kills jitter
        let dir = atan2(dy, dx)
        if let ld = lastDir {
            let turn = wrap(dir - ld)
            if abs(turn) < 1.3 { pendingDrive += turn; lastInput = now }
        }
        lastDir = dir
        lastPoint = f.p
    }

    func step(dt: Double) {
        if grabbed {
            angle += pendingDrive
            omega += (pendingDrive / max(dt, 1e-3) - omega) * min(1, dt * 18)
            if now - lastInput > 0.09 { omega *= exp(-dt * 10) }   // resting finger brakes
        } else {
            angle += omega * dt
            let decel = (0.3 + 0.16 * abs(omega)) * dt
            omega = abs(omega) <= decel ? 0 : omega - decel * (omega > 0 ? 1 : -1)
        }
        pendingDrive = 0
        omega = max(-70, min(70, omega))

        let notch = Int(floor(angle / (2 * .pi / Double(notches))))
        if notch != lastNotch {
            let speed = abs(omega) * Double(notches) / (2 * .pi)
            Feedback.shared.fire(.tick, weight: Float(max(0.3, 1 - speed / 60)), sound: speed < 90)
            kick = 1
            lastNotch = notch
        }
        kick = max(0, kick - dt * 14)
    }

    func draw(_ ctx: CGContext) {
        let c = ToySpace.center
        let r: CGFloat = 92
        Draw.circle(ctx, c, r, fill: Palette.surface)
        Draw.ring(ctx, c, r, color: Palette.line)

        // Notch marks rotate with the wheel.
        ctx.setStrokeColor(Palette.line)
        ctx.setLineWidth(2)
        ctx.setLineCap(.round)
        for i in 0..<notches {
            let a = angle + Double(i) / Double(notches) * 2 * .pi
            ctx.move(to: CGPoint(x: c.x + cos(a) * (r - 14), y: c.y + sin(a) * (r - 14)))
            ctx.addLine(to: CGPoint(x: c.x + cos(a) * (r - 4), y: c.y + sin(a) * (r - 4)))
        }
        ctx.strokePath()
        // Marker so slow turns are visible.
        let m = angle + .pi / 2
        Draw.circle(ctx, CGPoint(x: c.x + cos(m) * (r - 32), y: c.y + sin(m) * (r - 32)), 6, fill: Palette.accent)

        // Pawl.
        let y0 = c.y + r + 3 + CGFloat(kick) * 3
        ctx.beginPath()
        ctx.move(to: CGPoint(x: c.x - 6, y: y0 + 12))
        ctx.addLine(to: CGPoint(x: c.x + 6, y: y0 + 12))
        ctx.addLine(to: CGPoint(x: c.x, y: y0))
        ctx.closePath()
        ctx.setFillColor(Palette.accent)
        ctx.fillPath()

        Draw.text(String(format: "%.0f rpm", abs(omega) * 60 / (2 * .pi)), at: CGPoint(x: 14, y: 14), size: 10, align: .left, in: ctx)
    }

    private func wrap(_ a: Double) -> Double {
        var a = a
        while a > .pi { a -= 2 * .pi }
        while a < -.pi { a += 2 * .pi }
        return a
    }
}
