import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let box = ToyBox()
    private lazy var panel = ToyPanel(toy: box.current)
    private var settingsWindow: NSWindow?
    private var previousApp: NSRunningApplication?

    func applicationDidFinishLaunching(_ note: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = StatusIcon.make()
        statusItem.button?.setAccessibilityLabel("fidgetpad")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        box.onChange = { [weak self] in self?.syncCanvas() }
        syncCanvas()
        panel.canvas.onKey = { [weak self] e in self?.handleKey(e) ?? false }
        panel.canvas.onClickWhileUnlocked = { [weak self] in self?.lockIfPossible() ?? false }

        HotKey.shared.onPress = { [weak self] in self?.togglePanel() }
        HotKey.shared.register(Settings.shared.shortcut)
        TouchStream.shared.onFrame = { [weak self] touches in self?.panel.canvas.deliver(touches) }

        // Switching to another app (⌘-Tab, Mission Control…) always gives the cursor back.
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.unlock()
        }
        _ = Feedback.shared   // open the actuator up front

        // `--show [toy-id]` opens the panel at launch (handy during development).
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--show") {
            if i + 1 < args.count { box.select(args[i + 1]) }
            showPanel()
        }
    }

    func applicationWillTerminate(_ note: Notification) { CursorLock.shared.release() }

    private func syncCanvas() {
        panel.canvas.toy = box.current
        panel.canvas.pager = (box.toys.count, box.index)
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
        for toy in box.toys + [box.lab] {
            if toy === box.lab { menu.addItem(.separator()) }
            let item = NSMenuItem(title: toy.title, action: #selector(pickToy(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = toy.id
            item.state = box.current === toy ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let settings = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)
        menu.addItem(NSMenuItem(title: "Quit fidgetpad", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func pickToy(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        box.select(id)
        showPanel()
    }

    // MARK: Panel

    @objc func togglePanel() {
        panel.isVisible ? closePanel() : showPanel()
    }

    private func showPanel() {
        if !panel.isVisible {
            if !panel.setFrameUsingName("ToyPanel") { placeNearPointer() }
            panel.orderFrontRegardless()
        }
        panel.canvas.setRunning(true)
        TouchStream.shared.start()
        _ = lockIfPossible()
    }

    private func closePanel() {
        unlock()
        panel.saveFrame(usingName: "ToyPanel")
        panel.orderOut(nil)
        panel.canvas.setRunning(false)
        TouchStream.shared.stop()
        if let app = previousApp, NSApp.isActive { app.activate() }
        previousApp = nil
    }

    /// Hides and freezes the cursor over the panel so the trackpad drives the toy.
    /// Returns false when locking is off or raw touches are unavailable.
    private func lockIfPossible() -> Bool {
        guard Settings.shared.lockCursor, TouchStream.shared.isAvailable, !CursorLock.shared.engaged else { return false }
        if !NSApp.isActive {
            let front = NSWorkspace.shared.frontmostApplication
            if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier { previousApp = front }
            NSApp.activate()
        }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(panel.canvas)
        let f = panel.frame
        CursorLock.shared.engage(at: CGPoint(x: f.midX, y: f.midY + ToyCanvasView.footer / 2))
        panel.canvas.locked = true
        return true
    }

    private func unlock() {
        CursorLock.shared.release()
        panel.canvas.locked = false
    }

    private func handleKey(_ e: NSEvent) -> Bool {
        switch Int(e.keyCode) {
        case 53:                                   // esc
            if CursorLock.shared.engaged { unlock() } else { closePanel() }
        case 123: box.step(-1)                     // ←
        case 124: box.step(1)                      // →
        default:
            guard let c = e.charactersIgnoringModifiers, let n = Int(c), n >= 1, n <= box.toys.count else { return false }
            box.select(box.toys[n - 1].id)
        }
        return true
    }

    private func placeNearPointer() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let vf = screen?.visibleFrame else { return }
        var f = panel.frame
        f.origin = CGPoint(x: vf.midX - f.width / 2, y: vf.midY - f.height / 2)
        panel.setFrame(f, display: false)
    }

    // MARK: Settings

    @objc private func openSettings() {
        closePanel()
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
