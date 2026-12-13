import CoreAudio
import Darwin
import GazeCore

/// Meeting (hard reason): which apps are recording from the microphone, via CoreAudio process objects (macOS 14+).
/// Event-driven: listeners on the process list, each process's running-input flag and the default input device.
@MainActor public final class MicrophoneSignal: ActivitySignal {
    /// One app using the mic. `ids` holds the raw process bundle id and the resolved app's id (either can be ignore-listed).
    struct User: Equatable { let ids: [String]; let name: String }
    private struct Key: Hashable { let object: AudioObjectID; let selector: AudioObjectPropertySelector }

    private let ignore: () -> [String]
    private var users: [User] = []
    private var listeners: [Key: AudioObjectPropertyListenerBlock] = [:]
    private var started = false

    public init(ignore: @escaping () -> [String]) { self.ignore = ignore }

    public func start() {
        guard !started else { return }
        started = true
        refresh()
    }

    public func stop() {
        started = false
        sync([])
        users = []
    }

    public func contribute(to activity: inout Activity) {
        for app in Self.meetingApps(users, ignore: ignore()) { activity.hardReasons.insert(.meeting(app: app)) }
    }

    nonisolated static func meetingApps(_ users: [User], ignore: [String]) -> [String] {
        users.filter { !$0.ids.contains(where: ignore.contains) }.map(\.name)
    }

    // MARK: CoreAudio

    private func refresh() {
        guard started else { return }
        let system = AudioObjectID(kAudioObjectSystemObject)
        let processes = Self.ids(system, kAudioHardwarePropertyProcessObjectList)
        let device: AudioObjectID = Self.value(system, kAudioHardwarePropertyDefaultInputDevice) ?? 0
        var want: Set<Key> = [Key(object: system, selector: kAudioHardwarePropertyProcessObjectList),
                              Key(object: system, selector: kAudioHardwarePropertyDefaultInputDevice)]
        if device != kAudioObjectUnknown { want.insert(Key(object: device, selector: kAudioDevicePropertyDeviceIsRunningSomewhere)) }
        processes?.forEach { want.insert(Key(object: $0, selector: kAudioProcessPropertyIsRunningInput)) }
        sync(want)

        guard let processes, !processes.isEmpty else {
            // Fallback when process objects are unsupported: any input use counts, unattributed.
            let running: UInt32 = device == kAudioObjectUnknown ? 0 : Self.value(device, kAudioDevicePropertyDeviceIsRunningSomewhere) ?? 0
            users = running != 0 ? [User(ids: [], name: "Microphone")] : []
            return
        }
        let me = getpid()
        users = processes.compactMap { process in
            guard (Self.value(process, kAudioProcessPropertyIsRunningInput) as UInt32?) == 1,
                  let pid: pid_t = Self.value(process, kAudioProcessPropertyPID), pid != me else { return nil }
            let raw = Self.string(process, kAudioProcessPropertyBundleID)
            let app = AppAttribution.attribute(bundleID: raw, pid: pid)
            return User(ids: [raw, app.bundleID].compactMap { $0 }, name: app.name)
        }
    }

    /// Adds listeners for `want`, removes stale ones (dead objects included; their removal errors are harmless).
    private func sync(_ want: Set<Key>) {
        for (key, block) in listeners where !want.contains(key) {
            var address = Self.address(key.selector)
            AudioObjectRemovePropertyListenerBlock(key.object, &address, .main, block)
            listeners[key] = nil
        }
        for key in want where listeners[key] == nil {
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            var address = Self.address(key.selector)
            if AudioObjectAddPropertyListenerBlock(key.object, &address, .main, block) == noErr { listeners[key] = block }
        }
    }

    private nonisolated static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private nonisolated static func value<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> T? {
        var address = address(selector)
        var size = UInt32(MemoryLayout<T>.size)
        let result = UnsafeMutablePointer<T>.allocate(capacity: 1)
        defer { result.deallocate() }
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, result) == noErr else { return nil }
        return result.pointee
    }

    private nonisolated static func ids(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> [AudioObjectID]? {
        var address = address(selector)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &address, 0, nil, &size) == noErr else { return nil }
        var list = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &list) == noErr else { return nil }
        return Array(list.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private nonisolated static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var ref: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &ref) == noErr, let ref else { return nil }
        let value = ref.takeRetainedValue() as String
        return value.isEmpty ? nil : value
    }
}
