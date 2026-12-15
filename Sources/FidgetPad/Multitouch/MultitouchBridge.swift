import Foundation

/// Runtime bridge to Apple's private MultitouchSupport.framework.
///
/// Every symbol is resolved with dlsym. If the framework or any symbol is missing,
/// `MultitouchBridge.shared` is nil and callers fall back to public APIs.
final class MultitouchBridge {
    typealias DeviceRef = UnsafeMutableRawPointer
    typealias ActuatorRef = UnsafeMutableRawPointer
    typealias ContactCallback = @convention(c) (
        DeviceRef?, UnsafeMutableRawPointer?, Int32, Double, Int32
    ) -> Int32

    static let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
    static let shared: MultitouchBridge? = MultitouchBridge()

    let createList: @convention(c) () -> Unmanaged<CFArray>?
    let getDeviceID: @convention(c) (DeviceRef, UnsafeMutablePointer<UInt64>) -> Int32
    let isBuiltIn: @convention(c) (DeviceRef) -> Bool
    let actuatorCreate: @convention(c) (UInt64) -> ActuatorRef?
    let actuatorOpen: @convention(c) (ActuatorRef) -> Int32
    let actuatorClose: @convention(c) (ActuatorRef) -> Int32
    let actuate: @convention(c) (ActuatorRef, Int32, UInt32, Float, Float) -> Int32
    let registerCallback: @convention(c) (DeviceRef, ContactCallback) -> Void
    let unregisterCallback: @convention(c) (DeviceRef, ContactCallback) -> Void
    let deviceStart: @convention(c) (DeviceRef, Int32) -> Int32
    let deviceStop: @convention(c) (DeviceRef) -> Int32

    /// Retained array of devices; keeps the device refs alive for the app's lifetime.
    private let devices: CFArray
    let device: DeviceRef
    let deviceID: UInt64

    private init?() {
        guard let h = dlopen(Self.path, RTLD_NOW) else { return nil }
        func sym<T>(_ name: String, _: T.Type) -> T? {
            guard let p = dlsym(h, name) else { return nil }
            return unsafeBitCast(p, to: T.self)
        }
        guard
            let createList = sym("MTDeviceCreateList", (@convention(c) () -> Unmanaged<CFArray>?).self),
            let getDeviceID = sym("MTDeviceGetDeviceID", (@convention(c) (DeviceRef, UnsafeMutablePointer<UInt64>) -> Int32).self),
            let isBuiltIn = sym("MTDeviceIsBuiltIn", (@convention(c) (DeviceRef) -> Bool).self),
            let actuatorCreate = sym("MTActuatorCreateFromDeviceID", (@convention(c) (UInt64) -> ActuatorRef?).self),
            let actuatorOpen = sym("MTActuatorOpen", (@convention(c) (ActuatorRef) -> Int32).self),
            let actuatorClose = sym("MTActuatorClose", (@convention(c) (ActuatorRef) -> Int32).self),
            let actuate = sym("MTActuatorActuate", (@convention(c) (ActuatorRef, Int32, UInt32, Float, Float) -> Int32).self),
            let registerCallback = sym("MTRegisterContactFrameCallback", (@convention(c) (DeviceRef, ContactCallback) -> Void).self),
            let unregisterCallback = sym("MTUnregisterContactFrameCallback", (@convention(c) (DeviceRef, ContactCallback) -> Void).self),
            let deviceStart = sym("MTDeviceStart", (@convention(c) (DeviceRef, Int32) -> Int32).self),
            let deviceStop = sym("MTDeviceStop", (@convention(c) (DeviceRef) -> Int32).self)
        else { return nil }

        self.createList = createList
        self.getDeviceID = getDeviceID
        self.isBuiltIn = isBuiltIn
        self.actuatorCreate = actuatorCreate
        self.actuatorOpen = actuatorOpen
        self.actuatorClose = actuatorClose
        self.actuate = actuate
        self.registerCallback = registerCallback
        self.unregisterCallback = unregisterCallback
        self.deviceStart = deviceStart
        self.deviceStop = deviceStop

        guard let list = createList()?.takeRetainedValue() else { return nil }
        let count = CFArrayGetCount(list)
        guard count > 0 else { return nil }
        var chosen: DeviceRef?
        for i in 0..<count {
            guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
            let dev = UnsafeMutableRawPointer(mutating: raw)
            if chosen == nil || isBuiltIn(dev) {
                chosen = dev
                if isBuiltIn(dev) { break }
            }
        }
        guard let dev = chosen else { return nil }
        var id: UInt64 = 0
        guard getDeviceID(dev, &id) == 0 else { return nil }
        self.devices = list
        self.device = dev
        self.deviceID = id
    }
}
