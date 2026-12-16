import AppKit

/// What a toy wants the finger to feel. Engines map these to concrete waveforms.
enum HapticEvent: CaseIterable {
    /// Smallest detent: spinner notches, texture grains.
    case tick
    /// Soft edge: entering a bubble, ridge crossings.
    case bump
    /// Sharp release: a bubble popping.
    case pop
    /// Heavy, low feel: hitting a wall, a big spin-up.
    case thud
    /// A distinctly different notch: the right number on the safe dial, a magnet catching.
    case detent
}

protocol Haptics: AnyObject {
    /// Human-readable engine name for the menu/settings.
    var name: String { get }
    /// `intensity` is 0...1 and is already scaled by the user's strength setting.
    func play(_ event: HapticEvent, intensity: Float)
}

enum HapticsFactory {
    static func make() -> Haptics {
        if ProcessInfo.processInfo.environment["FIDGETPAD_SYSTEM_HAPTICS"] == nil,
           let engine = MTHaptics() {
            return engine
        }
        return SystemHaptics()
    }
}

/// Public-API fallback. Only three patterns, all fairly faint.
final class SystemHaptics: Haptics {
    let name = "System (NSHapticFeedbackManager)"
    private let performer = NSHapticFeedbackManager.defaultPerformer

    func play(_ event: HapticEvent, intensity: Float) {
        guard intensity > 0.05 else { return }
        let pattern: NSHapticFeedbackManager.FeedbackPattern
        switch event {
        case .tick, .bump: pattern = .alignment
        case .pop, .detent: pattern = .levelChange
        case .thud: pattern = .generic
        }
        let fire = { self.performer.perform(pattern, performanceTime: .now) }
        if Thread.isMainThread { fire() } else { DispatchQueue.main.async(execute: fire) }
    }
}
