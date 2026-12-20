import AppKit
import CoreMediaIO
import Foundation
import GazeCore

/// Camera (hard reason): any CoreMediaIO device running somewhere. Event-driven: listeners on the device list and each device.
/// Reads only "is running" flags, so it needs no camera permission.
@MainActor public final class CameraSignal: ActivitySignal {
    struct Device: Equatable { let uid: String; let name: String }
    private struct Key: Hashable { let object: CMIOObjectID; let selector: CMIOObjectPropertySelector }

    private let enabled: () -> Bool
    private let ignoreDevices: () -> [String]
    var running: [Device] = []
    private var listeners: Set<Key> = []
    private var started = false
    private var recheck = RecheckGate()
    private var wakeObserver: NSObjectProtocol?
    private let now: () -> TimeInterval
    var listenerCount: Int { listeners.count }

    public init(enabled: @escaping () -> Bool, ignoreDevices: @escaping () -> [String],
                now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.now = now
        self.enabled = enabled
        self.ignoreDevices = ignoreDevices
    }

    public func start() {
        guard !started else { return }
        started = true
        // Listeners can die across sleep; re-register them all on wake.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.resubscribe() }
        }
        refresh()
    }

    /// Removes every listener; the C proc holds an unretained pointer, so this must run before the signal goes away.
    public func stop() {
        started = false
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        wakeObserver = nil
        sync([])
        running = []
    }

    public func contribute(to activity: inout Activity) {
        guard enabled() else { return }
        if started, recheck.isDue(now: now()) { refresh() } // a missed notification must not leave a stale reason
        let ignore = ignoreDevices()
        for device in running where !ignore.contains(device.uid) { activity.hardReasons.insert(.camera(device: device.name)) }
    }

    /// Every connected camera as (UID, name), for the Settings ignore list. Reads properties only, no permission.
    public static func devices() -> [(uid: String, name: String)] {
        let devices = ids(CMIOObjectID(kCMIOObjectSystemObject), CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices)) ?? []
        return devices.compactMap { device in
            guard let uid = string(device, CMIOObjectPropertySelector(kCMIODevicePropertyDeviceUID)) else { return nil }
            return (uid, string(device, CMIOObjectPropertySelector(kCMIOObjectPropertyName)) ?? "Camera")
        }
    }

    // MARK: CoreMediaIO

    /// Drops every listener and registers them again (a restarted daemon keeps the ids but forgets the listeners).
    func resubscribe() {
        guard started else { return }
        sync([])
        refresh()
    }

    fileprivate func refresh() {
        guard started else { return }
        recheck.mark(now: now())
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        let devices = Self.ids(system, CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices)) ?? []
        var want: Set<Key> = [Key(object: system, selector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices))]
        devices.forEach { want.insert(Key(object: $0, selector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere))) }
        sync(want)
        running = devices.compactMap { device in
            guard (Self.value(device, CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere)) as UInt32?) ?? 0 != 0,
                  let uid = Self.string(device, CMIOObjectPropertySelector(kCMIODevicePropertyDeviceUID)) else { return nil }
            return Device(uid: uid, name: Self.string(device, CMIOObjectPropertySelector(kCMIOObjectPropertyName)) ?? "Camera")
        }
    }

    /// Adds listeners for `want` and removes stale ones (removal errors for unplugged devices are harmless).
    private func sync(_ want: Set<Key>) {
        let context = Unmanaged.passUnretained(self).toOpaque()
        for key in listeners.subtracting(want) {
            var address = Self.address(key.selector)
            CMIOObjectRemovePropertyListener(key.object, &address, cameraListener, context)
            listeners.remove(key)
        }
        for key in want.subtracting(listeners) {
            var address = Self.address(key.selector)
            if CMIOObjectAddPropertyListener(key.object, &address, cameraListener, context) == noErr { listeners.insert(key) }
        }
    }

    private nonisolated static func address(_ selector: CMIOObjectPropertySelector) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(mSelector: selector, mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                                  mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }

    private nonisolated static func value<T>(_ object: CMIOObjectID, _ selector: CMIOObjectPropertySelector) -> T? {
        var address = address(selector)
        let size = UInt32(MemoryLayout<T>.size)
        var used: UInt32 = 0
        let result = UnsafeMutableRawPointer.allocate(byteCount: MemoryLayout<T>.size, alignment: MemoryLayout<T>.alignment)
        defer { result.deallocate() }
        result.initializeMemory(as: UInt8.self, repeating: 0, count: MemoryLayout<T>.size)
        guard CMIOObjectGetPropertyData(object, &address, 0, nil, size, &used, result) == noErr else { return nil }
        return result.load(as: T.self)
    }

    private nonisolated static func ids(_ object: CMIOObjectID, _ selector: CMIOObjectPropertySelector) -> [CMIOObjectID]? {
        var address = address(selector)
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr else { return nil }
        var list = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(object, &address, 0, nil, size, &used, &list) == noErr else { return nil }
        return Array(list.prefix(Int(used) / MemoryLayout<CMIOObjectID>.size))
    }

    private nonisolated static func string(_ object: CMIOObjectID, _ selector: CMIOObjectPropertySelector) -> String? {
        var address = address(selector)
        let size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var used: UInt32 = 0
        var ref: Unmanaged<CFString>?
        guard CMIOObjectGetPropertyData(object, &address, 0, nil, size, &used, &ref) == noErr, let ref else { return nil }
        return ref.takeRetainedValue() as String
    }
}

/// One C proc for every registration, so removal matches (blocks bridged from Swift never compare equal).
/// Runs on a CoreMediaIO thread; the signal is retained into the main-queue hop while still registered.
private func cameraListener(_: CMIOObjectID, _: UInt32, _: UnsafePointer<CMIOObjectPropertyAddress>?, _ context: UnsafeMutableRawPointer?) -> OSStatus {
    guard let context else { return noErr }
    let signal = Unmanaged<CameraSignal>.fromOpaque(context).takeUnretainedValue()
    DispatchQueue.main.async { MainActor.assumeIsolated { signal.refresh() } }
    return noErr
}
