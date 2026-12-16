import AppKit

/// The list of toys and which one is showing.
final class ToyBox {
    /// Every toy, in the built-in order.
    let all = ToyBox.makeToys()

    static func makeToys() -> [Toy] {
        [FlywheelToy(), ClickerToy(), PopSheetToy(), CombinationDialToy(), RubberBandToy(),
         GrainToy(), ZipperToy(), SliderToy(), SwitchesToy(), MagnetsToy(),
         NewtonsCradleToy(), JoystickToy(), MarbleToy(), ZenRakeToy()]
    }
    let lab = HapticLabToy()
    /// The toys the user keeps, in their order (Settings → Toys). Never empty.
    private(set) var toys: [Toy] = []
    private(set) var current: Toy
    var onChange: (() -> Void)?

    init() {
        let s = Settings.shared
        let start = s.startupToy == "last" ? s.lastToy : s.startupToy
        current = all.first { $0.id == start } ?? all[0]
        refresh()
        Feedback.shared.toyScale = s.hapticScale(for: current.id)
    }

    /// Re-reads order and visibility from Settings.
    func refresh() {
        let s = Settings.shared
        let rank = Dictionary(s.toyOrder.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        let ordered = all.enumerated().sorted {
            (rank[$0.element.id] ?? 1000 + $0.offset) < (rank[$1.element.id] ?? 1000 + $1.offset)
        }.map(\.element)
        let shown = ordered.filter { !s.hiddenToys.contains($0.id) }
        toys = shown.isEmpty ? ordered : shown
        onChange?()
    }

    var index: Int { toys.firstIndex { $0 === current } ?? -1 }

    func select(_ id: String) {
        guard let t = (all + [lab]).first(where: { $0.id == id }) else { return }
        current = t
        if t !== lab { Settings.shared.lastToy = id }
        Feedback.shared.toyScale = Settings.shared.hapticScale(for: id)
        onChange?()
    }

    func step(_ delta: Int) {
        let i = index < 0 ? 0 : (index + delta + toys.count) % toys.count
        select(toys[i].id)
    }
}

/// Borderless floating panel. It only takes focus when the cursor gets locked.
final class ToyPanel: NSPanel {
    let canvas: ToyCanvasView

    init(toy: Toy) {
        canvas = ToyCanvasView(toy: toy)
        super.init(contentRect: NSRect(origin: .zero, size: Self.contentSize(for: Settings.shared.panelSize)),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        setFrameAutosaveName("ToyPanel")

        let container = NSView()
        container.wantsLayer = true
        container.layer?.cornerRadius = 16
        container.layer?.masksToBounds = true
        canvas.frame = container.bounds
        canvas.autoresizingMask = [.width, .height]
        container.addSubview(canvas)
        contentView = container
    }

    override var canBecomeKey: Bool { true }

    static func contentSize(for size: PanelSize) -> NSSize {
        NSSize(width: (504 * size.scale).rounded(), height: (300 * size.scale).rounded() + ToyCanvasView.footer)
    }

    /// Resizes to the chosen size, keeping the panel's centre where it was.
    func applySize(_ size: PanelSize) {
        let s = Self.contentSize(for: size)
        guard frame.size != s else { return }
        let c = CGPoint(x: frame.midX, y: frame.midY)
        setFrame(NSRect(x: c.x - s.width / 2, y: c.y - s.height / 2, width: s.width, height: s.height), display: true)
    }
}
