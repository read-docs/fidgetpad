import Foundation

/// One finger on the trackpad, decoded from the private contact record.
struct Touch {
    var id: Int32          // stable while the finger stays down
    var state: Int32       // 1 start … 4 touching … 7 out of range
    var x: Float           // 0…1, left → right
    var y: Float           // 0…1, bottom → top
    var vx: Float          // normalized units per second
    var vy: Float
    var size: Float        // total capacitance, ~0…2
    var pressure: Float
    var majorAxis: Float
    var minorAxis: Float

    var isTouching: Bool { state >= 3 && state <= 5 }
}

/// Streams raw trackpad contacts to the main thread.
///
/// The C callback cannot capture context, so it reports into this singleton.
final class TouchStream {
    static let shared = TouchStream()
    static let recordSize = 96

    /// Called on the main thread with every frame (can be an empty array when fingers lift).
    var onFrame: (([Touch]) -> Void)?
    /// True when the private API is available.
    var isAvailable: Bool { MultitouchBridge.shared != nil }
    private(set) var isRunning = false

    private let lock = NSLock()
    private var pending: [Touch]?

    func start() {
        guard !isRunning, let bridge = MultitouchBridge.shared else { return }
        bridge.registerCallback(bridge.device, touchStreamCallback)
        _ = bridge.deviceStart(bridge.device, 0)
        isRunning = true
    }

    func stop() {
        guard isRunning, let bridge = MultitouchBridge.shared else { return }
        bridge.unregisterCallback(bridge.device, touchStreamCallback)
        // Stops only this process's contact stream; system cursor input is unaffected.
        _ = bridge.deviceStop(bridge.device)
        isRunning = false
    }

    static func decode(_ base: UnsafeRawPointer, count: Int) -> [Touch] {
        var out: [Touch] = []
        out.reserveCapacity(count)
        for i in 0..<count {
            let p = base + i * recordSize
            func f(_ o: Int) -> Float { p.loadUnaligned(fromByteOffset: o, as: Float.self) }
            func n(_ o: Int) -> Int32 { p.loadUnaligned(fromByteOffset: o, as: Int32.self) }
            out.append(Touch(
                id: n(16), state: n(20),
                x: f(32), y: f(36), vx: f(40), vy: f(44),
                size: f(48), pressure: f(52),
                majorAxis: f(60), minorAxis: f(64)))
        }
        return out
    }

    fileprivate func deliver(_ touches: [Touch]) {
        lock.lock()
        let needsDispatch = pending == nil
        pending = touches          // coalesce: only the newest frame matters
        lock.unlock()
        guard needsDispatch else { return }
        DispatchQueue.main.async { [self] in
            lock.lock()
            let frame = pending ?? []
            pending = nil
            lock.unlock()
            onFrame?(frame)
        }
    }
}

private let touchStreamCallback: MultitouchBridge.ContactCallback = { _, touches, count, _, _ in
    let touches = touches.map { TouchStream.decode(UnsafeRawPointer($0), count: Int(max(0, count))) } ?? []
    TouchStream.shared.deliver(touches)
    return 0
}
