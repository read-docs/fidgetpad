import AppKit
import SwiftUI

/// Which toy is showing. Shared by the panel header and the status menu.
final class ToyBox: ObservableObject {
    let toys: [Toy] = [FlywheelToy(), PopSheetToy(), GrainToy()]
    let lab = HapticLabToy()
    @Published var current: Toy

    init() {
        let last = Settings.shared.lastToy
        current = toys.first { $0.id == last } ?? toys[0]
    }

    var all: [Toy] { toys + [lab] }

    func select(_ id: String) {
        guard let t = all.first(where: { $0.id == id }) else { return }
        current = t
        if t.id != lab.id { Settings.shared.lastToy = id }
    }
}

/// Floating panel that does not activate the app, so the app you were in keeps focus.
final class ToyPanel: NSPanel {
    let box: ToyBox
    let canvas: ToyCanvasView

    init(box: ToyBox) {
        self.box = box
        self.canvas = ToyCanvasView(toy: box.current)
        super.init(contentRect: NSRect(x: 0, y: 0, width: 400, height: 380),
                   styleMask: [.nonactivatingPanel, .titled, .closable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        appearance = NSAppearance(named: .darkAqua)
        backgroundColor = NSColor(cgColor: Palette.plate)
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
        setFrameAutosaveName("ToyPanel")

        let root = PanelRoot(box: box, canvas: canvas)
        contentView = NSHostingView(rootView: root)
    }

    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { close() }
}

private struct CanvasHost: NSViewRepresentable {
    let canvas: ToyCanvasView
    let toy: Toy
    func makeNSView(context: Context) -> ToyCanvasView { canvas }
    func updateNSView(_ v: ToyCanvasView, context: Context) {
        if v.toy !== toy { v.toy = toy }
    }
}

private struct PanelRoot: View {
    @ObservedObject var box: ToyBox
    let canvas: ToyCanvasView

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Spacer().frame(width: 52)   // room for the close button
                ForEach(box.all, id: \.id) { toy in
                    if toy.id != box.lab.id || box.current.id == box.lab.id {
                        Button { box.select(toy.id) } label: {
                            Image(systemName: toy.symbol)
                                .font(.system(size: 13, weight: .semibold))
                                .frame(width: 30, height: 24)
                                .background(RoundedRectangle(cornerRadius: 7)
                                    .fill(box.current.id == toy.id ? Color.white.opacity(0.14) : .clear))
                        }
                        .buttonStyle(.plain)
                        .help(toy.title)
                    }
                }
                Spacer()
                Text(box.current.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.trailing, 14)
            }
            .frame(height: 30)
            .padding(.top, 2)

            CanvasHost(canvas: canvas, toy: box.current)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Text(box.current.hint)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .padding(.bottom, 10)
                .padding(.horizontal, 12)
        }
        .frame(minWidth: 360, minHeight: 340)
        .ignoresSafeArea()
    }
}
