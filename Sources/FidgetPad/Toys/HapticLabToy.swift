import AppKit

/// Debug bench: one cell per actuation ID. Slide onto a cell to fire it, click to repeat.
final class HapticLabToy: Toy {
    let id = "lab"
    let title = "Haptic lab"
    let hint = "Slide onto a cell to fire that actuation ID."

    private let ids: [Int32] = Array(1...20)
    private let cols = 5, rows = 4
    private var hovered: Int?
    private var flash: [Int: Double] = [:]
    private var pressed = false
    private var mt: MTHaptics? { Feedback.shared.haptics as? MTHaptics }

    private func rect(_ i: Int) -> CGRect {
        let w = (ToySpace.width - 24) / CGFloat(cols), h = (ToySpace.height - 24) / CGFloat(rows)
        return CGRect(x: 12 + CGFloat(i % cols) * w, y: 12 + CGFloat(rows - 1 - i / cols) * h, width: w, height: h).insetBy(dx: 3, dy: 3)
    }

    private func fire(_ i: Int) {
        flash[i] = 1
        if let mt { mt.actuate(id: ids[i], throttle: false) } else { Feedback.shared.haptics.play(.pop, intensity: 1) }
    }

    func fingers(_ fingers: [Finger]) {
        guard let f = fingers.first else { hovered = nil; return }
        let i = ids.indices.first { rect($0).insetBy(dx: -3, dy: -3).contains(f.p) }
        if let i, i != hovered { fire(i) }
        hovered = i
    }

    func press(_ force: Double) {
        if force > 0.05 && !pressed { pressed = true; if let i = hovered { fire(i) } }
        else if force < 0.02 { pressed = false }
    }

    func step(dt: Double) {
        for (k, v) in flash { flash[k] = v - dt * 4 > 0 ? v - dt * 4 : nil }
    }

    func draw(_ ctx: CGContext) {
        for (i, id) in ids.enumerated() {
            let r = rect(i)
            let known = MTHaptics.waveformLabels[id] != nil
            Draw.roundRect(ctx, r, radius: 8, fill: Palette.with(Palette.accent, alpha: (known ? 0.12 : 0.03) + CGFloat(flash[i] ?? 0) * 0.6))
            Draw.text("\(id)", at: CGPoint(x: r.midX, y: r.midY + 6), size: 14, color: Palette.ink, weight: .semibold, in: ctx)
            Draw.text(MTHaptics.waveformLabels[id] ?? "?", at: CGPoint(x: r.midX, y: r.midY - 10), size: 8, in: ctx)
        }
        if mt == nil {
            Draw.text("Private actuator unavailable: system haptics", at: CGPoint(x: ToySpace.center.x, y: 6), size: 9, in: ctx)
        }
    }
}
