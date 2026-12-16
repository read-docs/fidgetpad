import AppKit

/// Hosts the current toy: maps trackpad fingers and click force into it, runs its
/// physics on the display link, and draws it plus a minimal footer.
final class ToyCanvasView: NSView {
    var toy: Toy { didSet { needsDisplay = true } }
    /// Titles and index of all toys, for the footer dots.
    var pager: (count: Int, index: Int) = (1, 0)
    /// True while the cursor is hidden and frozen: input comes from raw touches.
    var locked = false { didSet { fingerDots = []; toy.fingers([]); needsDisplay = true } }
    var onKey: ((NSEvent) -> Bool)?
    var onClickWhileUnlocked: (() -> Bool)?
    var onClickWhileLocked: (() -> Void)?

    static let footer: CGFloat = 34
    private var link: CADisplayLink?
    private var lastTimestamp: CFTimeInterval?
    private var fingerDots: [CGPoint] = []

    init(toy: Toy) {
        self.toy = toy
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        let l = displayLink(target: self, selector: #selector(tick(_:)))
        l.add(to: .main, forMode: .common)
        link = l
    }

    func setRunning(_ on: Bool) {
        link?.isPaused = !on
        lastTimestamp = nil
    }

    @objc private func tick(_ l: CADisplayLink) {
        let t = l.targetTimestamp
        let dt = lastTimestamp.map { min(1.0 / 20, max(1.0 / 240, t - $0)) } ?? 1.0 / 60
        lastTimestamp = t
        toy.step(dt: dt)
        needsDisplay = true
    }

    // MARK: Geometry

    /// Where ToySpace is drawn, in view coordinates.
    private var toyFrame: CGRect {
        let area = CGRect(x: 0, y: Self.footer, width: bounds.width, height: bounds.height - Self.footer)
        let s = min(area.width / ToySpace.width, area.height / ToySpace.height)
        let w = ToySpace.width * s, h = ToySpace.height * s
        return CGRect(x: area.midX - w / 2, y: area.midY - h / 2, width: w, height: h)
    }

    private func toToySpace(_ p: CGPoint) -> CGPoint {
        let f = toyFrame
        return CGPoint(x: (p.x - f.minX) / f.width * ToySpace.width, y: (p.y - f.minY) / f.height * ToySpace.height)
    }

    // MARK: Input

    /// Raw trackpad contacts. Only used while locked; the whole pad maps onto the toy.
    func deliver(_ touches: [Touch]) {
        guard locked else { return }
        let fingers = touches.filter(\.isTouching).map {
            Finger(id: $0.id, p: CGPoint(x: CGFloat($0.x) * ToySpace.width, y: CGFloat($0.y) * ToySpace.height), size: $0.size)
        }
        fingerDots = fingers.map(\.p)
        toy.fingers(fingers)
    }

    /// Unlocked: the cursor over the toy acts as a finger.
    private func cursorFinger(_ e: NSEvent?) {
        guard !locked else { return }
        guard let e else { toy.fingers([]); return }
        let p = convert(e.locationInWindow, from: nil)
        guard toyFrame.contains(p) else { toy.fingers([]); return }
        toy.fingers([Finger(id: 0, p: toToySpace(p))])
    }

    private func force(_ e: NSEvent) -> Double {
        e.stage <= 0 ? 0 : Double(e.stage - 1) + Double(e.pressure)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    override func mouseMoved(with e: NSEvent) { cursorFinger(e) }
    override func mouseDragged(with e: NSEvent) { cursorFinger(e) }
    override func mouseExited(with e: NSEvent) { cursorFinger(nil) }

    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if !locked {
            if p.y < Self.footer { window?.performDrag(with: e); return }
            if onClickWhileUnlocked?() == true { return }
        } else {
            onClickWhileLocked?()
        }
        toy.press(max(0.06, force(e)))
    }

    override func pressureChange(with e: NSEvent) { toy.press(force(e)) }
    override func mouseUp(with e: NSEvent) { toy.press(0) }

    override func keyDown(with e: NSEvent) {
        if onKey?(e) != true { super.keyDown(with: e) }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.setFillColor(Palette.background)
        ctx.fill(bounds)

        let f = toyFrame
        ctx.saveGState()
        ctx.translateBy(x: f.minX, y: f.minY)
        ctx.scaleBy(x: f.width / ToySpace.width, y: f.height / ToySpace.height)
        toy.draw(ctx)
        for p in fingerDots { Draw.ring(ctx, p, 7, color: Palette.with(Palette.ink, alpha: 0.35)) }
        ctx.restoreGState()

        // Footer: title, page dots, and what Esc does.
        let y = Self.footer / 2
        Draw.text(toy.title, at: CGPoint(x: 16, y: y), size: 11, color: Palette.ink, weight: .semibold, align: .left, in: ctx)
        let dotGap: CGFloat = 10
        let x0 = bounds.midX - CGFloat(pager.count - 1) * dotGap / 2
        for i in 0..<pager.count {
            Draw.circle(ctx, CGPoint(x: x0 + CGFloat(i) * dotGap, y: y), 2.5,
                        fill: i == pager.index ? Palette.ink : Palette.with(Palette.ink, alpha: 0.2))
        }
        let narrow = bounds.width < 480   // the Small size: keep clear of the page dots
        let help = locked ? (narrow ? "esc frees cursor" : "← →  ·  esc frees cursor")
                          : (narrow ? "esc closes" : "click to play  ·  esc closes")
        Draw.text(help, at: CGPoint(x: bounds.width - 16, y: y), size: 10, align: .right, in: ctx)
    }
}
