import AppKit
import ServiceManagement
import SwiftUI

/// View state lives in a class: the SwiftUI `@State` macro needs Xcode's macro plugin,
/// which a command-line-tools-only setup does not ship.
final class SettingsViewModel: ObservableObject {
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published var loginError: String?
    @Published var recording = false
    /// The toy being dragged in the Toys grid.
    @Published var dragging: String?
    var monitor: Any?
    let onShortcutChange: (Shortcut) -> Bool
    let settings = Settings.shared
    /// Every toy, in the built-in order.
    let catalog: [Toy]

    init(toys: [Toy], onShortcutChange: @escaping (Shortcut) -> Bool) {
        catalog = toys
        self.onShortcutChange = onShortcutChange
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

    // MARK: Toy order

    /// Every toy in the user's order.
    var orderedToys: [Toy] {
        let rank = Dictionary(settings.toyOrder.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        return catalog.enumerated().sorted {
            (rank[$0.element.id] ?? 1000 + $0.offset) < (rank[$1.element.id] ?? 1000 + $1.offset)
        }.map(\.element)
    }

    /// Moves `id` into `target`'s place.
    func move(_ id: String, onto target: String) {
        var ids = orderedToys.map(\.id)
        guard id != target, let from = ids.firstIndex(of: id), let to = ids.firstIndex(of: target) else { return }
        ids.remove(at: from)
        ids.insert(id, at: to)
        settings.toyOrder = ids
    }

    func toggleShown(_ id: String) {
        if settings.hiddenToys.contains(id) {
            settings.hiddenToys.remove(id)
        } else if settings.hiddenToys.count < catalog.count - 1 {   // keep at least one
            settings.hiddenToys.insert(id)
        } else {
            NSSound.beep()
        }
    }

    func resetToys() {
        settings.toyOrder = []
        settings.hiddenToys = []
    }
}

// MARK: - Window

/// The Settings window: a toolbar of tabs, each a SwiftUI pane that sizes the window to fit.
final class SettingsTabs: NSTabViewController {
    init(model: SettingsViewModel) {
        super.init(nibName: nil, bundle: nil)
        tabStyle = .toolbar
        add(GeneralPane(model: model), "General", "gearshape")
        add(AppearancePane(model: model), "Appearance", "paintpalette")
        add(ToysPane(model: model), "Toys", "square.grid.2x2")
        add(FeelPane(model: model), "Haptics & Sound", "hand.tap")
    }

    required init?(coder: NSCoder) { fatalError() }

    private func add(_ view: some View, _ title: String, _ symbol: String) {
        let host = NSHostingController(rootView: view)
        host.sizingOptions = [.preferredContentSize]
        host.title = title   // the tab controller shows it as the window title
        let item = NSTabViewItem(viewController: host)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        addTabViewItem(item)
    }
}

// MARK: - Building blocks

private let paneWidth: CGFloat = 520

/// A rounded group of rows, like System Settings.
private struct Card<Content: View>: View {
    var title: String?
    var trailing: AnyView?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if title != nil || trailing != nil {
                HStack {
                    if let title { Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary) }
                    Spacer()
                    trailing
                }
                .padding(.horizontal, 4)
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .background(RoundedRectangle(cornerRadius: 10).fill(.quinary))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator.opacity(0.6), lineWidth: 0.5))
        }
    }
}

/// One line in a Card: a label (and optional note) on the left, a control on the right.
private struct Row<Control: View>: View {
    var label: String
    var note: String?
    var divider = true
    @ViewBuilder var control: Control

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                    if let note { Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 12)
                control
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            if divider { Divider().padding(.leading, 14) }
        }
    }
}

private struct Pane<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 18) { content }
            .padding(20)
            .frame(width: paneWidth)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Renders toys into images in a given theme, for the theme cards and the toy grid.
enum ToyThumbnail {
    private static var cache: [String: NSImage] = [:]

    static func image(_ toy: Toy, theme: ThemeChoice, accentHex: String, size: CGSize) -> NSImage {
        let dark = Theme.systemIsDark
        let key = "\(toy.id)|\(theme.rawValue)|\(dark)|\(accentHex)|\(size.width)x\(size.height)"
        if let hit = cache[key] { return hit }
        let img = render(toy, Theme.named(theme, systemDark: dark), CGColor.fromHex(accentHex), size)
        cache[key] = img
        return img
    }

    private static func render(_ toy: Toy, _ theme: Theme, _ accent: CGColor?, _ size: CGSize) -> NSImage {
        let scale: CGFloat = 2
        guard let ctx = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                                  bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return NSImage() }
        Palette.apply(theme, accent: accent)
        defer { Palette.applySettings() }
        ctx.scaleBy(x: scale, y: scale)
        ctx.setFillColor(Palette.background)
        ctx.fill(CGRect(origin: .zero, size: size))
        // Fit ToySpace with a small margin, like the panel does.
        let s = min(size.width / ToySpace.width, size.height / ToySpace.height) * 0.94
        ctx.translateBy(x: (size.width - ToySpace.width * s) / 2, y: (size.height - ToySpace.height * s) / 2)
        ctx.scaleBy(x: s, y: s)
        toy.draw(ctx)
        guard let cg = ctx.makeImage() else { return NSImage() }
        return NSImage(cgImage: cg, size: size)
    }
}

// MARK: - General

private struct GeneralPane: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject var model: SettingsViewModel

    var body: some View {
        Pane {
            Card(title: "Opening") {
                Row(label: "Toggle shortcut", note: model.recording ? "Press the new keys, or Esc to cancel." : nil) {
                    Button { model.recording ? model.stopRecording() : model.startRecording() } label: {
                        Text(model.recording ? "Recording…" : settings.shortcut.displayString)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .frame(minWidth: 90)
                    }
                    .controlSize(.large)
                    .tint(model.recording ? .accentColor : nil)
                    .buttonStyle(.bordered)
                }
                Row(label: "Start with") {
                    Picker("", selection: $settings.startupToy) {
                        Text("Last toy played").tag("last")
                        Divider()
                        ForEach(model.catalog, id: \.id) { Text($0.title).tag($0.id) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                Row(label: "Launch at login", note: model.loginError, divider: false) {
                    Toggle("", isOn: Binding(get: { model.launchAtLogin }, set: { model.setLaunchAtLogin($0) }))
                        .toggleStyle(.switch).labelsHidden()
                }
            }
            Card(title: "Window") {
                Row(label: "Size") {
                    Picker("", selection: $settings.panelSize) {
                        ForEach(PanelSize.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                Row(label: "Opens", divider: false) {
                    Picker("", selection: $settings.panelPlacement) {
                        ForEach(PanelPlacement.allCases) { Text($0.label).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
            Card(title: "Cursor") {
                Row(label: "Hide and lock the cursor while playing",
                    note: "Esc frees the cursor; click the toy to lock it again.", divider: false) {
                    Toggle("", isOn: $settings.lockCursor).toggleStyle(.switch).labelsHidden()
                }
            }
        }
        .onDisappear { model.stopRecording() }
    }
}

// MARK: - Appearance

/// Accent swatches offered next to the colour well.
private let accentPresets = ["#73E0B8", "#5AA9FF", "#A78BFA", "#F472B6", "#FB923C", "#FACC15", "#F87171"]

private struct AppearancePane: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject var model: SettingsViewModel

    private var previewToy: Toy { model.catalog.first { $0.id == "flywheel" } ?? model.catalog[0] }

    var body: some View {
        Pane {
            VStack(alignment: .leading, spacing: 8) {
                Text("Theme").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.horizontal, 4)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 3), spacing: 14) {
                    ForEach(ThemeChoice.allCases) { themeCard($0) }
                }
            }
            Card(title: "Accent colour") {
                HStack(spacing: 12) {
                    swatch(nil)
                    ForEach(accentPresets, id: \.self) { swatch($0) }
                    Spacer()
                    ColorPicker("", selection: customAccent, supportsOpacity: false)
                        .labelsHidden()
                        .help("Any colour")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
        }
    }

    private func themeCard(_ choice: ThemeChoice) -> some View {
        let selected = settings.theme == choice
        let size = CGSize(width: 150, height: 92)
        return Button { settings.theme = choice } label: {
            VStack(spacing: 7) {
                ZStack(alignment: .topTrailing) {
                    if choice == .system {
                        // Half dark, half light.
                        HStack(spacing: 0) {
                            thumb(.graphite, size).frame(width: size.width / 2, alignment: .leading).clipped()
                            thumb(.paper, size).frame(width: size.width / 2, alignment: .trailing).clipped()
                        }
                    } else {
                        thumb(choice, size)
                    }
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(.white, Color.accentColor)
                            .padding(6)
                    }
                }
                .frame(width: size.width, height: size.height)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: selected ? 2.5 : 1))
                Text(choice.label).font(.system(size: 12, weight: selected ? .semibold : .regular))
            }
        }
        .buttonStyle(.plain)
    }

    private func thumb(_ choice: ThemeChoice, _ size: CGSize) -> some View {
        Image(nsImage: ToyThumbnail.image(previewToy, theme: choice, accentHex: settings.accentHex, size: size))
            .resizable()
            .frame(width: size.width, height: size.height)
    }

    /// A round button that sets the accent; `nil` is the theme's own.
    private func swatch(_ hex: String?) -> some View {
        let selected = settings.accentHex == (hex ?? "")
        let fill = hex.flatMap(CGColor.fromHex).map { Color(cgColor: $0) } ?? themeAccent
        return Button { settings.accentHex = hex ?? "" } label: {
            ZStack {
                Circle().fill(fill)
                if hex == nil {
                    Image(systemName: "wand.and.stars").font(.system(size: 10, weight: .semibold)).foregroundStyle(.black.opacity(0.6))
                } else if selected {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.black.opacity(0.6))
                }
            }
            .frame(width: 24, height: 24)
            .padding(3)
            .overlay(Circle().strokeBorder(selected ? Color.primary.opacity(0.7) : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .help(hex == nil ? "The theme's own accent" : hex!)
    }

    private var themeAccent: Color {
        Color(cgColor: Theme.named(settings.theme, systemDark: Theme.systemIsDark).accent)
    }

    private var customAccent: Binding<Color> {
        Binding(get: { CGColor.fromHex(settings.accentHex).map { Color(cgColor: $0) } ?? themeAccent },
                set: { settings.accentHex = NSColor($0).cgColor.hexString ?? "" })
    }
}

// MARK: - Toys

private struct ToysPane: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject var model: SettingsViewModel

    var body: some View {
        Pane {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Your toys").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset") { withAnimation { model.resetToys() } }
                        .buttonStyle(.link)
                        .font(.system(size: 12))
                        .disabled(settings.toyOrder.isEmpty && settings.hiddenToys.isEmpty)
                }
                .padding(.horizontal, 4)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 12) {
                    ForEach(model.orderedToys, id: \.id) { tile($0) }
                }
                Text("Click a toy to hide or show it. Drag to change the order of ← → and 1–9.")
                    .font(.caption).foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
            }
        }
    }

    private func tile(_ toy: Toy) -> some View {
        let hidden = settings.hiddenToys.contains(toy.id)
        let size = CGSize(width: 110, height: 66)
        let number = model.orderedToys.filter { !settings.hiddenToys.contains($0.id) }.firstIndex { $0 === toy }
        return VStack(spacing: 5) {
            ZStack(alignment: .topLeading) {
                Image(nsImage: ToyThumbnail.image(toy, theme: settings.theme, accentHex: settings.accentHex, size: size))
                    .resizable()
                    .frame(width: size.width, height: size.height)
                    .saturation(hidden ? 0 : 1)
                    .opacity(hidden ? 0.35 : 1)
                if let number, number < 9 {
                    Text("\(number + 1)")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 17, height: 17)
                        .background(Circle().fill(.black.opacity(0.45)))
                        .padding(5)
                }
                if hidden {
                    Image(systemName: "eye.slash.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(.secondary)
                        .frame(width: size.width, height: size.height)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.12)))
            Text(toy.title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(hidden ? .secondary : .primary)
                .lineLimit(1)
        }
        .opacity(model.dragging == toy.id ? 0.4 : 1)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { model.toggleShown(toy.id) } }
        .onDrag {
            model.dragging = toy.id
            return NSItemProvider(object: toy.id as NSString)
        }
        .onDrop(of: [.text], delegate: ReorderDrop(target: toy.id, model: model))
        .help(hidden ? "Hidden. Click to show." : "Click to hide. Drag to reorder.")
    }
}

private struct ReorderDrop: DropDelegate {
    let target: String
    let model: SettingsViewModel

    func dropEntered(info: DropInfo) {
        guard let dragged = model.dragging, dragged != target else { return }
        withAnimation(.easeOut(duration: 0.15)) { model.move(dragged, onto: target) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        model.dragging = nil
        return true
    }
}

// MARK: - Haptics & Sound

private struct FeelPane: View {
    @ObservedObject var settings = Settings.shared
    @ObservedObject var model: SettingsViewModel

    var body: some View {
        Pane {
            Card(title: "Haptics") {
                Row(label: "Strength") {
                    HStack(spacing: 8) {
                        Image(systemName: "hand.point.up.left").foregroundStyle(.secondary)
                        Slider(value: $settings.hapticStrength, in: 0...1).frame(width: 200)
                        Image(systemName: "hand.point.up.left.fill").foregroundStyle(.secondary)
                    }
                }
                Row(label: "Pop force", note: "How hard you press to pop a bubble.") {
                    HStack(spacing: 8) {
                        Text("Click").font(.caption).foregroundStyle(.secondary).fixedSize()
                        Slider(value: $settings.popForce, in: 0.15...1.6).frame(width: 170)
                        Text("Deep").font(.caption).foregroundStyle(.secondary).fixedSize()
                    }
                }
                Row(label: "Try it", note: Feedback.shared.haptics.name, divider: false) {
                    Button("Feel it") { Feedback.shared.fire(.pop, weight: 1) }
                        .help("Click with the trackpad: haptics only play while a finger touches it.")
                }
            }
            Card(title: "Sound") {
                Row(label: "Play sounds") {
                    Toggle("", isOn: $settings.soundEnabled).toggleStyle(.switch).labelsHidden()
                }
                Row(label: "Volume", divider: false) {
                    HStack(spacing: 8) {
                        Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                        Slider(value: $settings.soundVolume, in: 0...1).frame(width: 200)
                        Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
                    }
                    .disabled(!settings.soundEnabled)
                }
            }
            Card(title: "Strength per toy",
                 trailing: AnyView(Button("Reset") { settings.toyHaptics = [:] }
                    .buttonStyle(.link).font(.system(size: 12)).disabled(settings.toyHaptics.isEmpty))) {
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 10) {
                    ForEach(Array(stride(from: 0, to: model.catalog.count, by: 2)), id: \.self) { i in
                        GridRow {
                            perToy(model.catalog[i])
                            if i + 1 < model.catalog.count { perToy(model.catalog[i + 1]) }
                        }
                    }
                }
                .padding(14)
            }
        }
    }

    private func perToy(_ toy: Toy) -> some View {
        let value = settings.hapticScale(for: toy.id)
        return HStack(spacing: 8) {
            Text(toy.title).font(.system(size: 12)).frame(width: 92, alignment: .leading).lineLimit(1)
            Slider(value: Binding(get: { value },
                                  set: { settings.toyHaptics[toy.id] = abs($0 - 1) < 0.05 ? nil : $0 }),
                   in: 0...2)
                .controlSize(.small)
            Text(value == 1 ? "—" : String(format: "%.1f×", value))
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 30, alignment: .trailing)
        }
    }
}
