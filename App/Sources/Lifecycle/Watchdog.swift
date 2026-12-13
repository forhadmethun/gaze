import AppKit
import os

/// Aborts a hung app while a break overlay is up, so nobody is trapped (spec §10). WindowServer drops our windows on exit.
/// Measured with `SuspendingClock`, so system sleep never counts. Lives for the whole process.
final class Watchdog: @unchecked Sendable { // state guarded by `lock`
    private static let hangLimit: Duration = .seconds(6)
    private let lock = NSCondition() // signalled when an overlay is shown; the thread sleeps on it otherwise
    private var shownAt: SuspendingClock.Instant?
    private var maxLifetime: Duration = .zero
    private var lastBeat = SuspendingClock.now

    init() {
        let thread = Thread { [self] in
            while true {
                lock.withLock { while shownAt == nil { lock.wait() } } // no wake-ups while no overlay is up
                Thread.sleep(forTimeInterval: 0.5)
                check()
            }
        }
        thread.name = "Gaze watchdog"
        thread.start()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification] {
            center.addObserver(forName: name, object: nil, queue: nil) { [self] _ in heartbeat() }
        }
    }

    /// `maxLifetime` is break total + 60 s.
    func overlayShown(maxLifetime: TimeInterval) {
        lock.withLock {
            shownAt = .now
            lastBeat = .now
            self.maxLifetime = .seconds(maxLifetime)
            lock.signal()
        }
    }

    func overlayHidden() { lock.withLock { shownAt = nil } }

    /// Main thread, every tick.
    func heartbeat() { lock.withLock { lastBeat = .now } }

    private func check() {
        let now = SuspendingClock.now
        let reason: String? = lock.withLock {
            guard let shownAt else { return nil }
            if now - lastBeat > Self.hangLimit { return "main thread silent for \(now - lastBeat)" }
            if now - shownAt > maxLifetime { return "overlay shown for \(now - shownAt), limit \(maxLifetime)" }
            return nil
        }
        guard let reason else { return }
        // No cleanExit write: this is a crash, so the next launch abandons the break and counts it (spec §6.11).
        Logger(category: "watchdog").fault("watchdog abort: \(reason, privacy: .public)")
        abort()
    }
}
