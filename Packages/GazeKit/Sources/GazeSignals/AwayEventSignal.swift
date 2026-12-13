import AppKit
import GazeCore

/// Lock, screensaver, sleep and fast-user-switch events, stamped on the shared mono clock and drained once per tick.
@MainActor public final class AwayEventSignal: ActivitySignal {
    private var queue: [AwayEvent] = []
    private var tokens: [(center: NotificationCenter, token: NSObjectProtocol)] = []

    public nonisolated init() {}

    func record(_ kind: AwayEvent.Kind) { queue.append(AwayEvent(kind: kind, mono: MonoClock.now())) }

    public func start() {
        guard tokens.isEmpty else { return }
        let dist = DistributedNotificationCenter.default()
        let ws = NSWorkspace.shared.notificationCenter
        let map: [(NotificationCenter, Notification.Name, AwayEvent.Kind)] = [
            (dist, .init("com.apple.screenIsLocked"), .lock),
            (dist, .init("com.apple.screenIsUnlocked"), .unlock),
            (dist, .init("com.apple.screensaver.didstart"), .screensaverStart),
            (dist, .init("com.apple.screensaver.didstop"), .screensaverStop),
            (ws, NSWorkspace.willSleepNotification, .willSleep),
            (ws, NSWorkspace.didWakeNotification, .didWake),
            (ws, NSWorkspace.screensDidSleepNotification, .screensSleep),
            (ws, NSWorkspace.screensDidWakeNotification, .screensWake),
            (ws, NSWorkspace.sessionDidResignActiveNotification, .sessionResign),
            (ws, NSWorkspace.sessionDidBecomeActiveNotification, .sessionActive),
        ]
        for (center, name, kind) in map {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.record(kind) }
            }
            tokens.append((center, token))
        }
    }

    public func stop() {
        tokens.forEach { $0.center.removeObserver($0.token) }
        tokens.removeAll()
    }

    public func contribute(to activity: inout Activity) {
        activity.events.append(contentsOf: queue)
        queue.removeAll()
    }
}
