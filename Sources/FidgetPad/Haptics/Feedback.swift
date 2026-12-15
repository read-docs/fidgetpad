import Foundation

/// Single entry point toys use: plays a haptic and (optionally) a matching sound,
/// both scaled by the user's settings.
final class Feedback {
    static let shared = Feedback()
    let haptics: Haptics = HapticsFactory.make()
    private let settings = Settings.shared

    /// `weight` is how hard this particular event is (0…1), before user scaling.
    func fire(_ event: HapticEvent, weight: Float = 1, sound: Bool = true) {
        let w = max(0, min(1, weight))
        haptics.play(event, intensity: w * Float(settings.hapticStrength))
        if sound && settings.soundEnabled {
            SoundEngine.shared.play(event, volume: w * Float(settings.soundVolume))
        }
    }
}
