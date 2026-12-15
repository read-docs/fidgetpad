import AppKit

/// A notched wheel with inertia. Circle a finger anywhere on the trackpad to spin it:
/// the wheel follows how much your finger's direction of travel turns, so any circle,
/// big or small, anywhere on the pad, drives it. Each notch passing the pawl is a tick.
final class FlywheelToy: Toy {
    let id = "flywheel"
    let title = "Flywheel"
    let symbol = "circle.dashed"
    let hint = "Circle a finger anywhere on the trackpad. Rest it to brake."

    private let notches = 20
    private var angle: Double = 0          // radians, CCW positive
    private var omega: Double = 0          // rad/s
    private var pendingDrive: Double = 0   // radians accumulated from input since last step
    private var grabbed = false
    private var lastInput: Double = 0      // time of last movement while grabbed
    private var lastNotch = 0
    private var pawlKick: Double = 0       // 0…1 pawl deflection animation
    private var totalTurns: Double = 0

    // Touch tracking
    private var trackID: Int32?
    private var lastPoint: CGPoint?
    private var lastDir: Double?
    // Mouse tracking
    private var lastMouseAngle: Double?

    private var now: Double { CACurrentMediaTime() }

    // MARK: Input

    func touches(_ touches: [Touch], size: CGSize) {
        if lastMouseAngle != nil { return }   // a cursor drag is already driving the wheel
        let down = touches.filter(\.isTouching)
        // One finger spins. Two or more are probably scrolling: let go.
        guard down.count == 1, let t = down.first else {
            release()
            return
        }
        if trackID != t.id {
            trackID = t.id
            lastPoint = nil
            lastDir = nil
        }
        grabbed = true
        // Trackpads are ~1.68:1; correct so circles stay circles.
        let p = CGPoint(x: Double(t.x) * 1.68, y: Double(t.y))
        guard let lp = lastPoint else { lastPoint = p; return }
        let dx = p.x - lp.x, dy = p.y - lp.y
        let dist = hypot(dx, dy)
        guard dist > 0.006 else { return }   // wait for a meaningful step; kills jitter
        let dir = atan2(dy, dx)
        if let ld = lastDir {
            let turn = wrap(dir - ld)
            if abs(turn) < 1.3 {             // a sharp reversal is not a circle
                pendingDrive += turn
                lastInput = now
            }
        }
        lastDir = dir
        lastPoint = p
    }

    private func release() {
        trackID = nil
        lastPoint = nil
        lastDir = nil
        grabbed = false
    }

    func mouseDown(_ p: CGPoint, size: CGSize) {
        lastMouseAngle = atan2(p.y - center(size).y, p.x - center(size).x)
        grabbed = true
        lastInput = now
    }

    func mouseDragged(_ p: CGPoint, size: CGSize) {
        let a = atan2(p.y - center(size).y, p.x - center(size).x)
        if let la = lastMouseAngle {
            pendingDrive += wrap(a - la)
            lastInput = now
        }
        lastMouseAngle = a
    }

    func mouseUp(_ p: CGPoint, size: CGSize) {
        lastMouseAngle = nil
        grabbed = trackID != nil
    }

    // MARK: Physics

    func step(dt: Double, size: CGSize) {
        if grabbed {
            let target = pendingDrive / max(dt, 1e-3)
            // Follow the finger closely but keep an estimate of its speed for the fling.
            angle += pendingDrive
            omega += (target - omega) * min(1, dt * 18)
            if now - lastInput > 0.09 {
                omega *= exp(-dt * 10)        // a resting finger brakes the wheel
            }
        } else {
            angle += omega * dt
            let decel = (0.3 + 0.16 * abs(omega)) * dt
            omega = abs(omega) <= decel ? 0 : omega - decel * (omega > 0 ? 1 : -1)
        }
        pendingDrive = 0
        omega = max(-70, min(70, omega))
        totalTurns = angle / (2 * .pi)

        let notch = Int(floor(angle / (2 * .pi / Double(notches))))
        if notch != lastNotch {
            let speed = abs(omega) * Double(notches) / (2 * .pi)   // notches per second
            // Slow turns feel like a crisp ratchet; fast spins soften into a purr.
            let weight = Float(max(0.3, 1.0 - speed / 60))
            Feedback.shared.fire(.tick, weight: weight, sound: speed < 90)
            pawlKick = 1
            lastNotch = notch
        }
        pawlKick = max(0, pawlKick - dt * 14)
    }

    // MARK: Drawing

    private func center(_ size: CGSize) -> CGPoint { CGPoint(x: size.width / 2, y: size.height / 2 + 8) }

    func draw(_ ctx: CGContext, size: CGSize) {
        let c = center(size)
        let r = min(size.width, size.height) * 0.36

        // Soft shadow under the wheel.
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 18, color: Palette.with(.black, alpha: 0.5))
        ctx.setFillColor(Palette.plateHi)
        ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        ctx.restoreGState()

        // Motion ghosts when spinning fast.
        let blur = min(1, abs(omega) / 35)
        if blur > 0.05 {
            for k in 1...3 {
                drawWheel(ctx, c: c, r: r, angle: angle - omega * 0.006 * Double(k), alpha: 0.18 * blur)
            }
        }
        drawWheel(ctx, c: c, r: r, angle: angle, alpha: 1)

        // Pawl at the top; it kicks outward each time a notch passes.
        let kick = CGFloat(pawlKick) * 5
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y + r + 4)
        ctx.rotate(by: -CGFloat(pawlKick) * 0.18 * (omega >= 0 ? 1 : -1))
        ctx.beginPath()
        ctx.move(to: CGPoint(x: -7, y: 14 + kick))
        ctx.addLine(to: CGPoint(x: 7, y: 14 + kick))
        ctx.addLine(to: CGPoint(x: 0, y: -6 + kick))
        ctx.closePath()
        ctx.setFillColor(Palette.coral)
        ctx.fillPath()
        ctx.restoreGState()

        let rpm = abs(omega) * 60 / (2 * .pi)
        TextDraw.draw(String(format: "%.0f rpm", rpm), at: CGPoint(x: 16, y: 18), size: 11,
                      color: Palette.dim, align: .left, in: ctx)
        TextDraw.draw(String(format: "%.1f turns", totalTurns), at: CGPoint(x: size.width - 16, y: 18),
                      size: 11, color: Palette.dim, align: .right, in: ctx)
    }

    private func drawWheel(_ ctx: CGContext, c: CGPoint, r: CGFloat, angle: Double, alpha: CGFloat) {
        ctx.saveGState()
        ctx.setAlpha(alpha)
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: CGFloat(angle))

        // Disk with notches cut into the rim.
        // Clip to the disk, then cut the holes out with an even-odd clip.
        ctx.addEllipse(in: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r))
        ctx.clip()
        let path = CGMutablePath()
        path.addRect(CGRect(x: -2 * r, y: -2 * r, width: 4 * r, height: 4 * r))
        let notchR = r * 0.085
        for i in 0..<notches {
            let a = Double(i) / Double(notches) * 2 * .pi
            let p = CGPoint(x: cos(a) * Double(r), y: sin(a) * Double(r))
            path.addEllipse(in: CGRect(x: p.x - notchR, y: p.y - notchR, width: 2 * notchR, height: 2 * notchR))
        }
        // Five spoke windows.
        for i in 0..<5 {
            let a = Double(i) / 5 * 2 * .pi
            let p = CGPoint(x: cos(a) * Double(r) * 0.55, y: sin(a) * Double(r) * 0.55)
            let wr = r * 0.2
            path.addEllipse(in: CGRect(x: p.x - wr, y: p.y - wr, width: 2 * wr, height: 2 * wr))
        }
        ctx.addPath(path)
        ctx.clip(using: .evenOdd)
        let colors = [Palette.with(Palette.mint, alpha: 1), Palette.with(Palette.mint, alpha: 0.55)] as CFArray
        let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
        ctx.drawRadialGradient(grad, startCenter: CGPoint(x: -r * 0.3, y: r * 0.3), startRadius: 0,
                               endCenter: .zero, endRadius: r * 1.2, options: [.drawsAfterEndLocation])
        ctx.resetClip()   // CGContext keeps the transform; only the clip is reset

        // Hub and a marker so slow rotation is visible.
        ctx.setFillColor(Palette.plate)
        ctx.fillEllipse(in: CGRect(x: -r * 0.16, y: -r * 0.16, width: r * 0.32, height: r * 0.32))
        ctx.setFillColor(Palette.butter)
        ctx.fillEllipse(in: CGRect(x: -r * 0.06, y: r * 0.72, width: r * 0.12, height: r * 0.12))
        ctx.restoreGState()
    }

    private func wrap(_ a: Double) -> Double {
        var a = a
        while a > .pi { a -= 2 * .pi }
        while a < -.pi { a += 2 * .pi }
        return a
    }
}
