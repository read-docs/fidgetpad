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

    init(onShortcutChange: @escaping (Shortcut) -> Bool) { self.onShortcutChange = onShortcutChange }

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

struct SettingsView: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject var model: SettingsViewModel

    var body: some View {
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
            Section("Toys") {
                Slider(value: $settings.popForce, in: 0.15...1.6) {
                    Text("Pop force")
                } minimumValueLabel: { Text("Click") } maximumValueLabel: { Text("Deep") }
                Toggle("Hide and lock the cursor while playing", isOn: $settings.lockCursor)
                Text("Press Esc to free the cursor and click the toy to lock it again.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Sound") {
                Toggle("Play sounds", isOn: $settings.soundEnabled)
                Slider(value: $settings.soundVolume, in: 0...1) { Text("Volume") }
                    .disabled(!settings.soundEnabled)
            }
            Section("General") {
                HStack {
                    Text("Toggle shortcut")
                    Spacer()
                    Button(model.recording ? "Press keys…" : settings.shortcut.displayString) {
                        model.recording ? model.stopRecording() : model.startRecording()
                    }
                    .frame(minWidth: 110)
                }
                Toggle("Launch at login", isOn: Binding(get: { model.launchAtLogin },
                                                        set: { model.setLaunchAtLogin($0) }))
                if let loginError = model.loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 400)
        .onDisappear { model.stopRecording() }
    }

}
