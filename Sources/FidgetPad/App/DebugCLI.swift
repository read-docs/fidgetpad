import Foundation

enum DebugCLI {
    static func lineBuffered() { setvbuf(stdout, nil, _IOLBF, 0) }

    static func haptics(_ args: [String]) {
        lineBuffered()
        guard let mt = MTHaptics() else {
            print("MultitouchSupport actuator unavailable on this Mac.")
            exit(1)
        }
        var ids: [Int32] = []
        var arg2: Float = 0
        var i = 1
        while i < args.count {
            if args[i] == "--arg2", i + 1 < args.count { arg2 = Float(args[i + 1]) ?? 0; i += 2; continue }
            if let n = Int32(args[i]) { ids.append(n) }
            i += 1
        }
        if ids.isEmpty { ids = [1, 2, 3, 4, 5, 6, 15, 16] }
        print("Rest one finger lightly on the trackpad (don't click). Starting in 3 s…")
        Thread.sleep(forTimeInterval: 3)
        for id in ids {
            let label = MTHaptics.waveformLabels[id] ?? "unlabelled"
            print("ID \(id) (\(label)): ×3", terminator: "")
            fflush(stdout)
            for _ in 0..<3 {
                mt.actuate(id: id, arg1: 0, arg2: arg2, throttle: false)
                Thread.sleep(forTimeInterval: 0.35)
            }
            print()
            Thread.sleep(forTimeInterval: 1.0)
        }
        Thread.sleep(forTimeInterval: 0.3)
        exit(0)
    }

    static func touches() {
        lineBuffered()
        guard TouchStream.shared.isAvailable else {
            print("MultitouchSupport unavailable on this Mac.")
            exit(1)
        }
        var last = 0.0
        TouchStream.shared.onFrame = { touches in
            let now = Date().timeIntervalSince1970
            guard now - last > 0.1 else { return }
            last = now
            if touches.isEmpty { print("—"); return }
            for t in touches {
                print(String(format: "id %2d state %d  pos %.3f,%.3f  vel %+.2f,%+.2f  size %.2f  pressure %.1f  axes %.1f/%.1f",
                             t.id, t.state, t.x, t.y, t.vx, t.vy, t.size, t.pressure, t.majorAxis, t.minorAxis))
            }
        }
        TouchStream.shared.start()
        print("Touch the trackpad. Ctrl-C to stop.")
        RunLoop.main.run()
    }
}
