import AppKit
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private let box = ToyBox()
    private lazy var panel = ToyPanel(box: box)
    private var settingsWindow: NSWindow?
    private var bag = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ note: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = StatusIcon.make()
        statusItem.button?.setAccessibilityLabel("fidgetpad")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        panel.delegate = self
        HotKey.shared.onPress = { [weak self] in self?.togglePanel() }
        HotKey.shared.register(Settings.shared.shortcut)

        TouchStream.shared.onFrame = { [weak self] touches in
            self?.panel.canvas.deliver(touches)
        }
        _ = Feedback.shared   // open the actuator up front

        // `--show [toy-id]` opens the panel at launch (handy during development).
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--show") {
            if i + 1 < args.count { box.select(args[i + 1]) }
            showPanel()
        }
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let show = NSMenuItem(title: panel.isVisible ? "Hide Toy" : "Show Toy", action: #selector(togglePanel), keyEquivalent: "")
        show.target = self
        menu.addItem(show)
        let sc = NSMenuItem(title: "Shortcut: \(Settings.shared.shortcut.displayString)", action: nil, keyEquivalent: "")
        sc.isEnabled = false
        menu.addItem(sc)
        menu.addItem(.separator())

        for toy in box.toys {
            let item = NSMenuItem(title: toy.title, action: #selector(pickToy(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = toy.id
            item.image = NSImage(systemSymbolName: toy.symbol, accessibilityDescription: nil)
            item.state = box.current.id == toy.id ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())

        let lab = NSMenuItem(title: "Haptic Lab", action: #selector(pickToy(_:)), keyEquivalent: "")
        lab.target = self
        lab.representedObject = box.lab.id
        menu.addItem(lab)
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit fidgetpad", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func pickToy(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        box.select(id)
        showPanel()
    }

    // MARK: Panel

    @objc func togglePanel() {
        panel.isVisible ? panel.close() : showPanel()
    }

    private func showPanel() {
        if !panel.isVisible {
            if !panel.setFrameUsingName("ToyPanel") { placeNearPointer() }
            panel.orderFrontRegardless()
        }
        panel.canvas.setRunning(true)
        TouchStream.shared.start()
    }

    private func placeNearPointer() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let vf = screen?.visibleFrame else { return }
        var f = panel.frame
        f.origin = CGPoint(x: mouse.x - f.width / 2, y: mouse.y - f.height - 20)
        f.origin.x = min(max(f.origin.x, vf.minX + 8), vf.maxX - f.width - 8)
        f.origin.y = min(max(f.origin.y, vf.minY + 8), vf.maxY - f.height - 8)
        panel.setFrame(f, display: false)
    }

    func windowWillClose(_ note: Notification) {
        guard (note.object as? NSWindow) === panel else { return }
        panel.saveFrame(usingName: "ToyPanel")
        panel.canvas.setRunning(false)
        TouchStream.shared.stop()
    }

    // MARK: Settings

    @objc private func openSettings() {
        if settingsWindow == nil {
            let view = SettingsView(model: SettingsViewModel { HotKey.shared.register($0) })
            let w = NSWindow(contentViewController: NSHostingController(rootView: view))
            w.title = "fidgetpad Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            settingsWindow = w
        }
        settingsWindow?.center()
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

/// Template menu-bar glyph: a notched ring with a dot, drawn in code.
enum StatusIcon {
    static func make() -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            let c = CGPoint(x: rect.midX, y: rect.midY)
            let ring = NSBezierPath()
            ring.appendArc(withCenter: c, radius: 6.5, startAngle: 0, endAngle: 360)
            ring.lineWidth = 1.8
            NSColor.black.setStroke()
            ring.stroke()
            for i in 0..<8 {
                let a = CGFloat(i) / 8 * 2 * .pi
                let p = NSBezierPath()
                p.move(to: CGPoint(x: c.x + cos(a) * 6.5, y: c.y + sin(a) * 6.5))
                p.line(to: CGPoint(x: c.x + cos(a) * 8.6, y: c.y + sin(a) * 8.6))
                p.lineWidth = 1.4
                p.stroke()
            }
            NSColor.black.setFill()
            NSBezierPath(ovalIn: CGRect(x: c.x - 2, y: c.y + 1.2, width: 4, height: 4)).fill()
            return true
        }
        img.isTemplate = true
        return img
    }
}
