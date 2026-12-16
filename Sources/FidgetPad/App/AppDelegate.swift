import AppKit
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private let box = ToyBox()
    private lazy var panel = ToyPanel(toy: box.current)
    private var settingsWindow: NSWindow?
    private var settingsTabs: SettingsTabs?
    /// The app that was in front before we took over, so closing can hand focus back.
    private var previousApp: NSRunningApplication?
    private var settingsChange: AnyCancellable?
    private var appearanceChange: NSKeyValueObservation?

    func applicationDidFinishLaunching(_ note: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = StatusIcon.make()
        statusItem.button?.setAccessibilityLabel("fidgetpad")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        box.onChange = { [weak self] in self?.syncCanvas() }
        syncCanvas()
        applyTheme()
        // `objectWillChange` fires before the new value is stored; hop a turn to read it.
        settingsChange = Settings.shared.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.settingsChanged() }
        appearanceChange = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.applyTheme() }
        }
        panel.canvas.onKey = { [weak self] e in self?.handleKey(e) ?? false }
        panel.canvas.onClickWhileUnlocked = { [weak self] in self?.lockIfPossible() ?? false }
        panel.canvas.onClickWhileLocked = { [weak self] in self?.takeFocus() }

        HotKey.shared.onPress = { [weak self] in self?.togglePanel() }
        HotKey.shared.register(Settings.shared.shortcut)
        TouchStream.shared.onFrame = { [weak self] touches in self?.panel.canvas.deliver(touches) }

        // Switching to another app (⌘-Tab, Mission Control…) takes the panel's key
        // status away; that always gives the cursor back.
        panel.delegate = self
        _ = Feedback.shared   // open the actuator up front

        // `--show [toy-id]` opens the panel at launch (handy during development).
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--show") {
            if i + 1 < args.count { box.select(args[i + 1]) }
            showPanel()
        }
        if let i = args.firstIndex(of: "--settings") {
            openSettings()
            if i + 1 < args.count, let tab = Int(args[i + 1]) { settingsTabs?.selectedTabViewItemIndex = tab }
        }
    }

    func applicationWillTerminate(_ note: Notification) { CursorLock.shared.release() }

    private func settingsChanged() {
        applyTheme()
        panel.applySize(Settings.shared.panelSize)
        box.refresh()
        Feedback.shared.toyScale = Settings.shared.hapticScale(for: box.current.id)
    }

    private func applyTheme() {
        Palette.applySettings()
        panel.canvas.needsDisplay = true
    }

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
            place()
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
        if NSApp.isActive, let app = previousApp { app.activate() }
        previousApp = nil
    }

    /// Hides and freezes the cursor over the panel so the trackpad drives the toy.
    /// Returns false when locking is off or raw touches are unavailable.
    private func lockIfPossible() -> Bool {
        guard Settings.shared.lockCursor, TouchStream.shared.isAvailable, !CursorLock.shared.engaged else { return false }
        // Become the active app while playing. Otherwise the app underneath still
        // reacts to clicks (text-selection cursor, cursor resets) even though the
        // click lands on our panel.
        takeFocus()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(panel.canvas)
        let f = panel.frame
        CursorLock.shared.engage(at: CGPoint(x: f.midX, y: f.midY + ToyCanvasView.footer / 2))
        panel.canvas.locked = true
        return true
    }

    func windowDidResignKey(_ note: Notification) { unlock() }

    private func takeFocus() {
        guard !NSApp.isActive else { return }
        let front = NSWorkspace.shared.frontmostApplication
        if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier { previousApp = front }
        // The forceful variant is deprecated, but the cooperative one is refused when
        // we're summoned by a hotkey. A click on the panel retries (see canvas).
        NSApp.activate(ignoringOtherApps: true)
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

    /// Positions the panel per Settings → General → Opens at, at the chosen size.
    private func place() {
        let s = Settings.shared
        switch s.panelPlacement {
        case .remember:
            if panel.setFrameUsingName("ToyPanel") {
                panel.applySize(s.panelSize)
            } else {
                panel.applySize(s.panelSize)
                centerOnPointerScreen()
            }
        case .center:
            panel.applySize(s.panelSize)
            centerOnPointerScreen()
        case .menuBar:
            panel.applySize(s.panelSize)
            guard let icon = statusItem.button?.window?.frame,
                  let vf = (statusItem.button?.window?.screen ?? NSScreen.main)?.visibleFrame else {
                centerOnPointerScreen(); return
            }
            var f = panel.frame
            f.origin.x = min(max(icon.midX - f.width / 2, vf.minX + 8), vf.maxX - f.width - 8)
            f.origin.y = vf.maxY - f.height - 8
            panel.setFrame(f, display: false)
        }
    }

    private func centerOnPointerScreen() {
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
            // Thumbnails get their own toy instances, so drawing them never disturbs a live toy.
            let model = SettingsViewModel(toys: ToyBox.makeToys()) { HotKey.shared.register($0) }
            let tabs = SettingsTabs(model: model)
            settingsTabs = tabs
            let w = NSWindow(contentViewController: tabs)
            w.title = "General"
            w.styleMask = [.titled, .closable]
            w.toolbarStyle = .preference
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
