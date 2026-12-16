import AVFoundation

/// Tiny synthesized sounds (no bundled audio files). Started lazily, stopped when idle.
final class SoundEngine {
    static let shared = SoundEngine()

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var next = 0
    private var buffers: [HapticEvent: [AVAudioPCMBuffer]] = [:]
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var started = false
    private var idleTimer: Timer?

    private init() {
        for _ in 0..<8 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        // A few variants per sound so repeats don't sound machine-gunned.
        for event in HapticEvent.allCases {
            buffers[event] = (0..<4).map { synth(event, seed: $0) }
        }
    }

    func play(_ event: HapticEvent, volume: Float) {
        guard volume > 0.01, let variants = buffers[event] else { return }
        if !started {
            do { try engine.start(); started = true } catch { return }
        }
        let p = players[next]
        next = (next + 1) % players.count
        p.volume = min(1, volume)
        p.pan = Float.random(in: -0.15...0.15)
        p.scheduleBuffer(variants.randomElement()!, at: nil, options: .interrupts)
        if !p.isPlaying { p.play() }
        scheduleIdleStop()
    }

    private func scheduleIdleStop() {
        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.players.forEach { $0.stop() }
            self.engine.stop()
            self.started = false
        }
    }

    private func synth(_ event: HapticEvent, seed: Int) -> AVAudioPCMBuffer {
        let sr = format.sampleRate
        let duration: Double
        switch event {
        case .tick: duration = 0.018
        case .bump: duration = 0.03
        case .pop: duration = 0.09
        case .thud: duration = 0.16
        case .detent: duration = 0.05
        }
        let frames = AVAudioFrameCount(sr * duration)
        let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buf.frameLength = frames
        let out = buf.floatChannelData![0]
        var rng = SplitMix(seed: UInt64(seed + 1) &* 0x9E37_79B9)
        let detune = 1 + Double(seed) * 0.04
        var lp: Double = 0
        for i in 0..<Int(frames) {
            let t = Double(i) / sr
            let noise = rng.nextUnit() * 2 - 1
            var s: Double
            switch event {
            case .tick:
                // Filtered click: short noise burst with a fast decay.
                lp += (noise - lp) * 0.55
                s = lp * exp(-t * 420) * 0.9
            case .bump:
                s = sin(2 * .pi * 520 * detune * t) * exp(-t * 160) * 0.5
                    + noise * exp(-t * 900) * 0.25
            case .pop:
                // Bubble pop: downward chirp plus a crack of noise.
                let f = 1400 * detune * exp(-t * 28) + 260
                s = sin(2 * .pi * f * t) * exp(-t * 48) * 0.7
                    + noise * exp(-t * 600) * 0.45
            case .thud:
                let f = 95 * detune + 60 * exp(-t * 30)
                s = sin(2 * .pi * f * t) * exp(-t * 22) * 0.9
            case .detent:
                // Metallic double click: two close transients with a ringing partial.
                let second = t > 0.012 ? exp(-(t - 0.012) * 500) : 0
                s = (exp(-t * 500) + second) * noise * 0.5
                    + sin(2 * .pi * 2100 * detune * t) * exp(-t * 90) * 0.25
            }
            // 2 ms fade-in to avoid a DC click.
            out[i] = Float(s * min(1, t / 0.002))
        }
        return buf
    }
}

/// Deterministic PRNG so the sound variants are stable between launches.
struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func nextUnit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}
