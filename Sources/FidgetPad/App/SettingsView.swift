import AppKit
import ServiceManagement
import SwiftUI

/// View state lives in a class: the SwiftUI `@State` macro needs Xcode's macro plugin,
/// which a command-line-tools-only setup does not ship.
final class SettingsViewModel: ObservableObject {
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published var loginError: String?
    @Published var recording = false
    var monitor: Any?
    let onShortcutChange: (Shortcut) -> Bool
    let settings = Settings.shared
    /// Every toy, in the built-in order.
    let catalog: [ToyInfo]

    init(toys: [ToyInfo], onShortcutChange: @escaping (Shortcut) -> Bool) {
        catalog = toys
        self.onShortcutChange = onShortcutChange
    }

    /// Every toy in the user's order.
    var orderedToys: [ToyInfo] {
        let rank = Dictionary(settings.toyOrder.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return catalog.enumerated().sorted {
            (rank[$0.element.id] ?? 1000 + $0.offset) < (rank[$1.element.id] ?? 1000 + $1.offset)
        }.map(\.element)
    }

    func move(_ id: String, by delta: Int) {
        var ids = orderedToys.map(\.id)
        guard let i = ids.firstIndex(of: id), ids.indices.contains(i + delta) else { return }
        ids.swapAt(i, i + delta)
        settings.toyOrder = ids
    }

    func setShown(_ id: String, _ shown: Bool) {
        if shown {
            settings.hiddenToys.remove(id)
        } else if settings.hiddenToys.count < catalog.count - 1 {   // keep at least one
            settings.hiddenToys.insert(id)
        }
    }

    func resetToys() {
        settings.toyOrder = []
        settings.hiddenToys = []
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "Could not change login item: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func startRecording() {
        recording = true
        HotKey.shared.unregister()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 /* esc */ { stopRecording(); return nil }
            let mods = Shortcut.carbonModifiers(from: event.modifierFlags)
            let isFKey = (96...122).contains(Int(event.keyCode))
            guard mods != 0 || isFKey else { NSSound.beep(); return nil }
            let new = Shortcut(keyCode: UInt32(event.keyCode), modifiers: mods)
            if onShortcutChange(new) { settings.shortcut = new } else { NSSound.beep() }
            stopRecording()
            return nil
        }
    }

    func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording { _ = onShortcutChange(settings.shortcut) }
        recording = false
    }
}

struct ToyInfo: Identifiable {
    let id: String
    let title: String
}

/// Accent swatches offered next to the colour well.
private let accentPresets = ["#73E0B8", "#5AA9FF", "#A78BFA", "#F472B6", "#FB923C", "#FACC15", "#F87171"]

struct SettingsView: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject var model: SettingsViewModel

    var body: some View {
        TabView {
            general.tabItem { Label("General", systemImage: "gearshape") }
            appearance.tabItem { Label("Appearance", systemImage: "paintpalette") }
            toys.tabItem { Label("Toys", systemImage: "square.grid.2x2") }
            hapticsAndSound.tabItem { Label("Haptics & Sound", systemImage: "hand.tap") }
        }
        .frame(width: 460, height: 500)
        .onDisappear { model.stopRecording() }
    }

    // MARK: General

    private var general: some View {
        Form {
            Section("Opening") {
                HStack {
                    Text("Toggle shortcut")
                    Spacer()
                    Button(model.recording ? "Press keys…" : settings.shortcut.displayString) {
                        model.recording ? model.stopRecording() : model.startRecording()
                    }
                    .frame(minWidth: 110)
                }
                Picker("Start with", selection: $settings.startupToy) {
                    Text("Last toy played").tag("last")
                    Divider()
                    ForEach(model.catalog) { Text($0.title).tag($0.id) }
                }
                Toggle("Launch at login", isOn: Binding(get: { model.launchAtLogin },
                                                        set: { model.setLaunchAtLogin($0) }))
                if let loginError = model.loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }
            Section("Window") {
                Picker("Size", selection: $settings.panelSize) {
                    ForEach(PanelSize.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                Picker("Opens", selection: $settings.panelPlacement) {
                    ForEach(PanelPlacement.allCases) { Text($0.label).tag($0) }
                }
            }
            Section("Cursor") {
                Toggle("Hide and lock the cursor while playing", isOn: $settings.lockCursor)
                Text("Press Esc to free the cursor and click the toy to lock it again.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: Appearance

    private var appearance: some View {
        Form {
            Section("Theme") {
                Picker("Theme", selection: $settings.theme) {
                    ForEach(ThemeChoice.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
            }
            Section("Accent colour") {
                HStack(spacing: 10) {
                    swatch(nil)
                    ForEach(accentPresets, id: \.self) { swatch($0) }
                    Spacer()
                    ColorPicker("Custom", selection: customAccent, supportsOpacity: false)
                        .labelsHidden()
                        .help("Pick any colour")
                }
                Text(settings.accentHex.isEmpty ? "Using the theme's own accent." : "Custom accent \(settings.accentHex).")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    /// A round button that sets the accent; `nil` is the theme default.
    private func swatch(_ hex: String?) -> some View {
        let selected = settings.accentHex == (hex ?? "")
        let fill: Color = hex.flatMap(CGColor.fromHex).map { Color(cgColor: $0) } ?? themeAccent
        return Button { settings.accentHex = hex ?? "" } label: {
            ZStack {
                Circle().fill(fill).frame(width: 20, height: 20)
                if hex == nil { Image(systemName: "circle.lefthalf.filled").font(.system(size: 9)).foregroundStyle(.white) }
            }
            .padding(2)
            .overlay(Circle().stroke(selected ? Color.primary : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .help(hex == nil ? "Theme default" : hex!)
    }

    private var themeAccent: Color {
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return Color(cgColor: Theme.named(settings.theme, systemDark: dark).accent)
    }

    private var customAccent: Binding<Color> {
        Binding(get: { CGColor.fromHex(settings.accentHex).map { Color(cgColor: $0) } ?? themeAccent },
                set: { settings.accentHex = NSColor($0).cgColor.hexString ?? "" })
    }

    // MARK: Toys

    private var toys: some View {
        Form {
            Section {
                ForEach(Array(model.orderedToys.enumerated()), id: \.element.id) { i, toy in
                    HStack {
                        Toggle(toy.title, isOn: Binding(get: { !settings.hiddenToys.contains(toy.id) },
                                                        set: { model.setShown(toy.id, $0) }))
                        Spacer()
                        Button { model.move(toy.id, by: -1) } label: { Image(systemName: "chevron.up") }
                            .disabled(i == 0)
                        Button { model.move(toy.id, by: 1) } label: { Image(systemName: "chevron.down") }
                            .disabled(i == model.catalog.count - 1)
                    }
                    .buttonStyle(.borderless)
                }
            } header: {
                HStack {
                    Text("Order and visibility")
                    Spacer()
                    Button("Reset") { model.resetToys() }.controlSize(.small)
                }
            } footer: {
                Text("Hidden toys are skipped by ← → and 1–9 and left out of the menu.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Pop sheet") {
                Slider(value: $settings.popForce, in: 0.15...1.6) {
                    Text("Pop force")
                } minimumValueLabel: { Text("Click") } maximumValueLabel: { Text("Deep") }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: Haptics & Sound

    private var hapticsAndSound: some View {
        Form {
            Section("Haptics") {
                HStack {
                    Image(systemName: "hand.point.up.left").foregroundStyle(.secondary)
                    Slider(value: $settings.hapticStrength, in: 0...1) {
                        Text("Strength")
                    } minimumValueLabel: { Text("Off") } maximumValueLabel: { Text("Strong") }
                }
                HStack {
                    Text(Feedback.shared.haptics.name).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Feel it") { Feedback.shared.fire(.pop, weight: 1) }
                        .help("Click with the trackpad: haptics only play while a finger touches it.")
                }
            }
            Section("Sound") {
                Toggle("Play sounds", isOn: $settings.soundEnabled)
                Slider(value: $settings.soundVolume, in: 0...1) { Text("Volume") }
                    .disabled(!settings.soundEnabled)
            }
            Section {
                ForEach(model.catalog) { toy in
                    Slider(value: Binding(get: { settings.hapticScale(for: toy.id) },
                                          set: { settings.toyHaptics[toy.id] = abs($0 - 1) < 0.04 ? nil : $0 }),
                           in: 0...2) {
                        Text(toy.title).frame(width: 110, alignment: .leading)
                    }
                }
            } header: {
                HStack {
                    Text("Per toy")
                    Spacer()
                    Button("Reset") { settings.toyHaptics = [:] }.controlSize(.small)
                }
            } footer: {
                Text("Scales each toy against the overall strength. The middle is normal.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
