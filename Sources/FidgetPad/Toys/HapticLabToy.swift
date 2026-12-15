import AppKit

/// Debug bench: one cell per actuation ID. Glide over a cell (finger on the pad) to
/// fire it, or click it. Used to learn what each waveform feels like.
final class HapticLabToy: Toy {
    let id = "lab"
    let title = "Haptic lab"
    let symbol = "waveform.path"
    let hint = "Glide over a cell or click it to fire that actuation ID."

    private let ids: [Int32] = Array(1...20)
    private let cols = 5
    private var hovered: Int?
    private var flash: [Int: Double] = [:]
    private var arg2: Float = 0
    private let arg2Choices: [Float] = [0, 1, 2]

    private var mt: MTHaptics? { Feedback.shared.haptics as? MTHaptics }

    private func cellRect(_ i: Int, _ size: CGSize) -> CGRect {
        let rows = (ids.count + cols - 1) / cols
        let w = (size.width - 32) / CGFloat(cols), h = (size.height - 92) / CGFloat(rows)
        let col = i % cols, row = rows - 1 - i / cols
        return CGRect(x: 16 + CGFloat(col) * w, y: 52 + CGFloat(row) * h, width: w, height: h).insetBy(dx: 3, dy: 3)
    }

    private func chipRect(_ i: Int, _ size: CGSize) -> CGRect {
        CGRect(x: size.width / 2 - 20 + CGFloat(i) * 46, y: 12, width: 40, height: 24)
    }

    private func fireCell(_ i: Int) {
        flash[i] = 1
        if let mt {
            mt.actuate(id: ids[i], arg1: 0, arg2: arg2, throttle: false)
        } else {
            Feedback.shared.haptics.play(.pop, intensity: 1)
        }
    }

    func mouseMoved(_ p: CGPoint?, size: CGSize) {
        let i = p.flatMap { p in ids.indices.first { cellRect($0, size).contains(p) } }
        if let i, i != hovered { fireCell(i) }
        hovered = i
    }

    func mouseDragged(_ p: CGPoint, size: CGSize) { mouseMoved(p, size: size) }

    func mouseDown(_ p: CGPoint, size: CGSize) {
        if let i = ids.indices.first(where: { cellRect($0, size).contains(p) }) { fireCell(i) }
        for (k, v) in arg2Choices.enumerated() where chipRect(k, size).contains(p) { arg2 = v }
    }

    func step(dt: Double, size: CGSize) {
        for (k, v) in flash { flash[k] = v - dt * 4 > 0 ? v - dt * 4 : nil }
    }

    func draw(_ ctx: CGContext, size: CGSize) {
        for (i, id) in ids.enumerated() {
            let r = cellRect(i, size)
            let known = MTHaptics.waveformLabels[id] != nil
            let f = CGFloat(flash[i] ?? 0)
            ctx.addPath(CGPath(roundedRect: r, cornerWidth: 8, cornerHeight: 8, transform: nil))
            ctx.setFillColor(Palette.with(known ? Palette.mint : Palette.ink, alpha: (known ? 0.18 : 0.07) + f * 0.6))
            ctx.fillPath()
            TextDraw.draw("\(id)", at: CGPoint(x: r.midX, y: r.midY + 6), size: 15, color: Palette.ink,
                          weight: .semibold, in: ctx)
            TextDraw.draw(MTHaptics.waveformLabels[id] ?? "?", at: CGPoint(x: r.midX, y: r.midY - 10), size: 9,
                          color: Palette.dim, in: ctx)
        }
        TextDraw.draw("arg2", at: CGPoint(x: size.width / 2 - 30, y: 24), size: 11, color: Palette.dim,
                      align: .right, in: ctx)
        for (k, v) in arg2Choices.enumerated() {
            let r = chipRect(k, size)
            let on = v == arg2
            ctx.addPath(CGPath(roundedRect: r, cornerWidth: 10, cornerHeight: 10, transform: nil))
            ctx.setFillColor(on ? Palette.with(Palette.mint, alpha: 0.9) : Palette.plateHi)
            ctx.fillPath()
            TextDraw.draw(String(format: "%.0f", v), at: CGPoint(x: r.midX, y: r.midY), size: 11,
                          color: on ? Palette.plate : Palette.ink, in: ctx)
        }
        if mt == nil {
            TextDraw.draw("Private actuator unavailable: using system haptics", at: CGPoint(x: size.width / 2, y: size.height - 14),
                          size: 10, color: Palette.coral, in: ctx)
        }
    }
}
