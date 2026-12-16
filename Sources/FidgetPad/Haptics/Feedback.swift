import Foundation

/// Single entry point toys use: plays a haptic and (optionally) a matching sound,
/// both scaled by the user's settings.
final class Feedback {
    static let shared = Feedback()
    let haptics: Haptics = HapticsFactory.make()
    private let settings = Settings.shared
    /// The playing toy's own haptic multiplier (Settings → Haptics → Per toy).
    var toyScale: Double = 1

    /// `weight` is how hard this particular event is (0…1), before user scaling.
    /// `soundAs` plays a different event's sound with this haptic.
    func fire(_ event: HapticEvent, weight: Float = 1, sound: Bool = true, soundAs: HapticEvent? = nil) {
        let w = max(0, min(1, weight))
        haptics.play(event, intensity: min(1, w * Float(settings.hapticStrength * toyScale)))
        if sound && settings.soundEnabled {
            SoundEngine.shared.play(soundAs ?? event, volume: w * Float(settings.soundVolume))
        }
    }
}
