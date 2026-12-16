import Foundation

/// Haptics through the private MTActuator API of MultitouchSupport.framework.
///
/// Waveform IDs known to exist (labels from community testing, see docs/PLAN.md):
///  1 weak click · 2 strong click · 3 buzz · 4 light tap · 5 medium tap
///  6 strong tap · 15 soft thud · 16 strong thud
final class MTHaptics: Haptics {
    let name = "Force Touch actuator (MultitouchSupport)"

    /// Community labels for the waveforms that exist. Subjective; verify in the Haptic lab.
    static let waveformLabels: [Int32: String] = [
        1: "weak click", 2: "strong click", 3: "buzz", 4: "light tap", 5: "medium tap",
        6: "strong tap", 15: "soft thud", 16: "strong thud",
    ]

    /// For each event: waveform IDs from faintest to strongest. `intensity` picks one.
    /// Tune these after feeling them in the Haptic lab.
    static var ladders: [HapticEvent: [Int32]] = [
        .tick: [4, 1, 5],
        .bump: [1, 5, 6],
        .pop:  [5, 6, 2],
        .thud: [15, 15, 16],
        .detent: [6, 6, 6],   // plus a follow-up thud, see play()
    ]

    private let bridge: MultitouchBridge
    private let queue = DispatchQueue(label: "fidgetpad.haptics", qos: .userInteractive)
    private var actuator: MultitouchBridge.ActuatorRef?
    private var lastFire: UInt64 = 0
    /// Minimum gap between pulses; the actuator smears anything faster.
    private let minGapNanos: UInt64 = 9_000_000

    init?() {
        guard let bridge = MultitouchBridge.shared else { return nil }
        self.bridge = bridge
        guard openActuator() else { return nil }
    }

    deinit {
        if let a = actuator { _ = bridge.actuatorClose(a) }
    }

    @discardableResult
    private func openActuator() -> Bool {
        if let a = actuator { _ = bridge.actuatorClose(a); actuator = nil }
        guard let a = bridge.actuatorCreate(bridge.deviceID) else { return false }
        guard bridge.actuatorOpen(a) == 0 else { return false }
        actuator = a
        return true
    }

    func play(_ event: HapticEvent, intensity: Float) {
        guard intensity > 0.02, let ladder = Self.ladders[event], !ladder.isEmpty else { return }
        let i = min(ladder.count - 1, Int(intensity * Float(ladder.count)))
        actuate(id: ladder[i])
        if event == .detent {
            // A detent has to stand out from ticks: strong tap, then a strong thud
            // right behind it, so it lands as one heavy double knock.
            queue.asyncAfter(deadline: .now() + 0.035) { [self] in actuate(id: 16, throttle: false) }
        }
    }

    /// Fires one raw waveform. Used by the toys (via `play`) and by the Haptic lab.
    func actuate(id: Int32, arg1: Float = 0, arg2: Float = 0, throttle: Bool = true) {
        queue.async { [self] in
            let now = DispatchTime.now().uptimeNanoseconds
            if throttle && now &- lastFire < minGapNanos { return }
            lastFire = now
            if actuator == nil { openActuator() }
            guard let a = actuator else { return }
            if bridge.actuate(a, id, 0, arg1, arg2) != 0 {
                // Handles can go stale (sleep/wake, device reset). Reopen once and retry.
                if openActuator(), let a = actuator {
                    _ = bridge.actuate(a, id, 0, arg1, arg2)
                }
            }
        }
    }
}
