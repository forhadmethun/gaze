import CoreMediaIO
import GazeCore

/// Camera (hard reason): any CoreMediaIO device running somewhere. Event-driven: listeners on the device list and each device.
/// Reads only "is running" flags, so it needs no camera permission.
@MainActor public final class CameraSignal: ActivitySignal {
    struct Device: Equatable { let uid: String; let name: String }
    private struct Key: Hashable { let object: CMIOObjectID; let selector: CMIOObjectPropertySelector }

    private let ignoreDevices: () -> [String]
    private var running: [Device] = []
    private var listeners: [Key: CMIOObjectPropertyListenerBlock] = [:]
    private var started = false

    public init(ignoreDevices: @escaping () -> [String]) { self.ignoreDevices = ignoreDevices }

    public func start() {
        guard !started else { return }
        started = true
        refresh()
    }

    public func stop() {
        started = false
        sync([])
        running = []
    }

    public func contribute(to activity: inout Activity) {
        let ignore = ignoreDevices()
        for device in running where !ignore.contains(device.uid) { activity.hardReasons.insert(.camera(device: device.name)) }
    }

    // MARK: CoreMediaIO

    private func refresh() {
        guard started else { return }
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

    /// Adds listeners for `want`, removes stale ones (removal errors for unplugged devices are harmless).
    private func sync(_ want: Set<Key>) {
        for (key, block) in listeners where !want.contains(key) {
            var address = Self.address(key.selector)
            CMIOObjectRemovePropertyListenerBlock(key.object, &address, .main, block)
            listeners[key] = nil
        }
        for key in want where listeners[key] == nil {
            let block: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            var address = Self.address(key.selector)
            if CMIOObjectAddPropertyListenerBlock(key.object, &address, .main, block) == noErr { listeners[key] = block }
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
        let result = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { result.deallocate() }
        guard CMIOObjectGetPropertyData(object, &address, 0, nil, size, &used, result) == noErr else { return nil }
        return result.pointee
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
