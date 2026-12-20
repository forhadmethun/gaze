import Foundation

/// Safety net for the event-driven signals (microphone, camera).
/// CoreAudio and CoreMediaIO can drop a "stopped" notification, for example across sleep or when `coreaudiod`
/// or the camera daemon restarts and silently drops every listener. The last "in use" would then stick and
/// keep Smart Pause deferring long after the call ended. The gate makes the signal re-read the state now and then.
struct RecheckGate {
    static let interval: TimeInterval = 5
    private var last: TimeInterval?

    /// True when the state was never read, or was last read `interval` seconds ago or more.
    func isDue(now: TimeInterval) -> Bool {
        last.map { now - $0 >= Self.interval } ?? true
    }

    mutating func mark(now: TimeInterval) { last = now }
}
