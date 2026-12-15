import AppKit

/// Hosts one toy: runs its physics on the display link, forwards input, draws it.
final class ToyCanvasView: NSView {
    var toy: Toy {
        didSet { toy.didAppear(); needsDisplay = true }
    }
    private var link: CADisplayLink?
    private var lastTimestamp: CFTimeInterval?

    init(toy: Toy) {
        self.toy = toy
        super.init(frame: .zero)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { false }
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
        toy.step(dt: dt, size: bounds.size)
        needsDisplay = true
    }

    func deliver(_ touches: [Touch]) { toy.touches(touches, size: bounds.size) }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        toy.draw(ctx, size: bounds.size)
    }

    // MARK: Mouse

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    private func point(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }
    override func mouseMoved(with e: NSEvent) { toy.mouseMoved(point(e), size: bounds.size) }
    override func mouseExited(with e: NSEvent) { toy.mouseMoved(nil, size: bounds.size) }
    override func mouseDown(with e: NSEvent) { toy.mouseDown(point(e), size: bounds.size) }
    override func mouseDragged(with e: NSEvent) { toy.mouseDragged(point(e), size: bounds.size) }
    override func mouseUp(with e: NSEvent) { toy.mouseUp(point(e), size: bounds.size) }
}
