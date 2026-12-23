import AppKit
import CoreAudio
import Darwin
import Foundation
import GazeCore

/// Meeting (hard reason): which apps are recording from the microphone, via CoreAudio process objects (macOS 14+).
/// Event-driven: listeners on the process list, each process's running-input flag and the default input device.
@MainActor public final class MicrophoneSignal: ActivitySignal {
    /// One app using the mic. `ids` holds the raw process bundle id and the resolved app's id (either can be ignore-listed).
    struct User: Equatable { let ids: [String]; let name: String }
    private struct Key: Hashable { let object: AudioObjectID; let selector: AudioObjectPropertySelector }

    private let enabled: () -> Bool
    private let ignore: () -> [String]
    var users: [User] = []
    private var listeners: Set<Key> = []
    private var started = false
    private var recheck = RecheckGate()
    private var wakeObserver: NSObjectProtocol?
    private let now: () -> TimeInterval
    var listenerCount: Int { listeners.count }

    public init(enabled: @escaping () -> Bool, ignore: @escaping () -> [String],
                now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.now = now
        self.enabled = enabled
        self.ignore = ignore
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
        users = []
    }

    public func contribute(to activity: inout Activity) {
        guard enabled() else { return }
        if started, recheck.isDue(now: now()) { refresh() } // a missed notification must not leave a stale reason
        for app in Self.meetingApps(users, ignore: ignore()) { activity.hardReasons.insert(.meeting(app: app)) }
    }

    /// "Hey Siri" (`corespeechd`) opens the mic for a few seconds whenever the speakers play a sound, so Gaze's own
    /// break-start sound looked like a call and ended the break. Never a meeting, whatever the user's ignore list says.
    nonisolated static let systemListeners: Set<String> = ["com.apple.CoreSpeech"]

    nonisolated static func meetingApps(_ users: [User], ignore: [String]) -> [String] {
        users.filter { !$0.ids.contains { systemListeners.contains($0) || ignore.contains($0) } }.map(\.name)
    }

    // MARK: CoreAudio

    /// Drops every listener and registers them again (a restarted daemon keeps the ids but forgets the listeners).
    func resubscribe() {
        guard started else { return }
        sync([])
        refresh()
    }

    fileprivate func refresh() {
        guard started else { return }
        recheck.mark(now: now())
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
            guard (Self.value(process, kAudioProcessPropertyIsRunningInput) as UInt32?) ?? 0 != 0,
                  let pid: pid_t = Self.value(process, kAudioProcessPropertyPID), pid != me else { return nil }
            let raw = Self.string(process, kAudioProcessPropertyBundleID)
            let app = AppAttribution.attribute(bundleID: raw, pid: pid)
            return User(ids: [raw, app.bundleID].compactMap { $0 }, name: app.name)
        }
    }

    /// Adds listeners for `want` and removes stale ones (dead objects included; their removal errors are harmless).
    private func sync(_ want: Set<Key>) {
        let context = Unmanaged.passUnretained(self).toOpaque()
        for key in listeners.subtracting(want) {
            var address = Self.address(key.selector)
            AudioObjectRemovePropertyListener(key.object, &address, micListener, context)
            listeners.remove(key)
        }
        for key in want.subtracting(listeners) {
            var address = Self.address(key.selector)
            if AudioObjectAddPropertyListener(key.object, &address, micListener, context) == noErr { listeners.insert(key) }
        }
    }

    private nonisolated static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private nonisolated static func value<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> T? {
        var address = address(selector)
        var size = UInt32(MemoryLayout<T>.size)
        let result = UnsafeMutableRawPointer.allocate(byteCount: MemoryLayout<T>.size, alignment: MemoryLayout<T>.alignment)
        defer { result.deallocate() }
        result.initializeMemory(as: UInt8.self, repeating: 0, count: MemoryLayout<T>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, result) == noErr else { return nil }
        return result.load(as: T.self)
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

/// One C proc for every registration, so removal matches (blocks bridged from Swift never compare equal).
/// Runs on a CoreAudio thread; the signal is retained into the main-queue hop while still registered.
private func micListener(_: AudioObjectID, _: UInt32, _: UnsafePointer<AudioObjectPropertyAddress>, _ context: UnsafeMutableRawPointer?) -> OSStatus {
    guard let context else { return noErr }
    let signal = Unmanaged<MicrophoneSignal>.fromOpaque(context).takeUnretainedValue()
    DispatchQueue.main.async { MainActor.assumeIsolated { signal.refresh() } }
    return noErr
}
