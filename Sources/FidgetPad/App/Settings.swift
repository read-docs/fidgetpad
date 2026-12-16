import AppKit
import Carbon.HIToolbox
import Combine

/// A key + modifier combination for the global toggle shortcut.
struct Shortcut: Equatable, Codable {
    var keyCode: UInt32
    /// Carbon modifier mask (cmdKey, optionKey, controlKey, shiftKey).
    var modifiers: UInt32

    static let `default` = Shortcut(keyCode: UInt32(kVK_ANSI_F), modifiers: UInt32(controlKey | optionKey))

    var displayString: String {
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + Self.keyName(keyCode)
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if flags.contains(.command) { m |= UInt32(cmdKey) }
        if flags.contains(.option) { m |= UInt32(optionKey) }
        if flags.contains(.control) { m |= UInt32(controlKey) }
        if flags.contains(.shift) { m |= UInt32(shiftKey) }
        return m
    }

    static func keyName(_ code: UInt32) -> String {
        let special: [Int: String] = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Escape: "⎋",
            kVK_Delete: "⌫", kVK_LeftArrow: "←", kVK_RightArrow: "→",
            kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
            kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        ]
        if let s = special[Int(code)] { return s }
        // Translate through the current keyboard layout.
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            return "#\(code)"
        }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue() as Data
        var dead: UInt32 = 0
        var chars = [UniChar](repeating: 0, count: 4)
        var len = 0
        let status = data.withUnsafeBytes { raw -> OSStatus in
            let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress!
            return UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDisplay), 0,
                                  UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit),
                                  &dead, chars.count, &len, &chars)
        }
        guard status == noErr, len > 0 else { return "#\(code)" }
        return String(utf16CodeUnits: chars, count: len).uppercased()
    }
}

/// Colour theme for the toy panel. `system` follows macOS: Graphite when dark, Paper when light.
enum ThemeChoice: String, CaseIterable, Identifiable {
    case system, graphite, midnight, paper, sand
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: "Match system"
        case .graphite: "Graphite"
        case .midnight: "Midnight"
        case .paper: "Paper"
        case .sand: "Sand"
        }
    }
}

/// Toy panel size. The panel keeps the trackpad's proportions, so it scales as a whole.
enum PanelSize: String, CaseIterable, Identifiable {
    case small, medium, large, huge
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var scale: CGFloat {
        switch self {
        case .small: 0.8
        case .medium: 1
        case .large: 1.3
        case .huge: 1.7
        }
    }
}

/// Where the toy panel appears when it opens.
enum PanelPlacement: String, CaseIterable, Identifiable {
    case remember, center, menuBar
    var id: String { rawValue }
    var label: String {
        switch self {
        case .remember: "Where I left it"
        case .center: "Centre of the screen"
        case .menuBar: "Below the menu-bar icon"
        }
    }
}

/// User preferences, persisted in UserDefaults.
final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    /// 0 = off … 1 = strongest.
    @Published var hapticStrength: Double { didSet { d.set(hapticStrength, forKey: "hapticStrength") } }
    @Published var soundEnabled: Bool { didSet { d.set(soundEnabled, forKey: "soundEnabled") } }
    @Published var soundVolume: Double { didSet { d.set(soundVolume, forKey: "soundVolume") } }
    @Published var shortcut: Shortcut {
        didSet { d.set(try? JSONEncoder().encode(shortcut), forKey: "shortcut") }
    }
    @Published var lastToy: String { didSet { d.set(lastToy, forKey: "lastToy") } }
    /// Click force needed to pop a bubble: 0…1 is a normal click getting firmer,
    /// 1 is a Force Touch deep press, above 1 is pushing further into it.
    @Published var popForce: Double { didSet { d.set(popForce, forKey: "popForce") } }
    /// Hide and freeze the cursor while the toy is open, so the trackpad belongs to the toy.
    @Published var lockCursor: Bool { didSet { d.set(lockCursor, forKey: "lockCursor") } }

    @Published var theme: ThemeChoice { didSet { d.set(theme.rawValue, forKey: "theme") } }
    /// Custom accent as "#RRGGBB"; empty means the theme's own accent.
    @Published var accentHex: String { didSet { d.set(accentHex, forKey: "accentHex") } }
    @Published var panelSize: PanelSize { didSet { d.set(panelSize.rawValue, forKey: "panelSize") } }
    @Published var panelPlacement: PanelPlacement { didSet { d.set(panelPlacement.rawValue, forKey: "panelPlacement") } }
    /// Toy ids in the user's order. Toys missing from it go at the end.
    @Published var toyOrder: [String] { didSet { d.set(toyOrder, forKey: "toyOrder") } }
    @Published var hiddenToys: Set<String> { didSet { d.set(Array(hiddenToys), forKey: "hiddenToys") } }
    /// "last" to reopen the last toy played, or a toy id.
    @Published var startupToy: String { didSet { d.set(startupToy, forKey: "startupToy") } }
    /// Per-toy haptic multiplier, 0…2. Missing means 1.
    @Published var toyHaptics: [String: Double] { didSet { d.set(toyHaptics, forKey: "toyHaptics") } }

    private init() {
        d.register(defaults: ["hapticStrength": 0.6, "soundEnabled": true, "soundVolume": 0.5, "lastToy": "flywheel",
                              "popForce": 1.0, "lockCursor": true, "theme": "graphite", "accentHex": "",
                              "panelSize": "medium", "panelPlacement": "remember", "startupToy": "last"])
        popForce = d.double(forKey: "popForce")
        lockCursor = d.bool(forKey: "lockCursor")
        hapticStrength = d.double(forKey: "hapticStrength")
        soundEnabled = d.bool(forKey: "soundEnabled")
        soundVolume = d.double(forKey: "soundVolume")
        lastToy = d.string(forKey: "lastToy") ?? "flywheel"
        if let data = d.data(forKey: "shortcut"), let s = try? JSONDecoder().decode(Shortcut.self, from: data) {
            shortcut = s
        } else {
            shortcut = .default
        }
        theme = ThemeChoice(rawValue: d.string(forKey: "theme") ?? "") ?? .graphite
        accentHex = d.string(forKey: "accentHex") ?? ""
        panelSize = PanelSize(rawValue: d.string(forKey: "panelSize") ?? "") ?? .medium
        panelPlacement = PanelPlacement(rawValue: d.string(forKey: "panelPlacement") ?? "") ?? .remember
        toyOrder = d.stringArray(forKey: "toyOrder") ?? []
        hiddenToys = Set(d.stringArray(forKey: "hiddenToys") ?? [])
        startupToy = d.string(forKey: "startupToy") ?? "last"
        toyHaptics = (d.dictionary(forKey: "toyHaptics") as? [String: Double]) ?? [:]
    }

    func hapticScale(for toyID: String) -> Double { toyHaptics[toyID] ?? 1 }
}
