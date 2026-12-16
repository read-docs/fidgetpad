import AppKit

/// The list of toys and which one is showing.
final class ToyBox {
    let toys: [Toy] = [
        FlywheelToy(), ClickerToy(), PopSheetToy(), CombinationDialToy(), RubberBandToy(),
        GrainToy(), ZipperToy(), SliderToy(), SwitchesToy(), MagnetsToy(),
        NewtonsCradleToy(), JoystickToy(), MarbleToy(), ZenRakeToy(),
    ]
    let lab = HapticLabToy()
    private(set) var current: Toy
    var onChange: (() -> Void)?

    init() {
        let last = Settings.shared.lastToy
        current = toys.first { $0.id == last } ?? toys[0]
    }

    var index: Int { toys.firstIndex { $0 === current } ?? -1 }

    func select(_ id: String) {
        guard let t = (toys + [lab]).first(where: { $0.id == id }) else { return }
        current = t
        if t !== lab { Settings.shared.lastToy = id }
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
        super.init(contentRect: NSRect(x: 0, y: 0, width: 504, height: 300 + ToyCanvasView.footer),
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
}
