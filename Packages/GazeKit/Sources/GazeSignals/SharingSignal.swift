import AppKit
import GazeCore

public let screenCaptureUIBundleID = "com.apple.screencaptureui"

/// The first watched id holding a display-sleep assertion, else `screencaptureui` if running, else nil (spec §7 sharing).
public func sharingApp(assertionHolders: [String], runningBundleIDs: Set<String>, watched: [String]) -> String? {
    watched.first(where: assertionHolders.contains) ?? (runningBundleIDs.contains(screenCaptureUIBundleID) ? screenCaptureUIBundleID : nil)
}

/// `screencaptureui` can linger after a recording, and sharing is a hard reason with no soft cap, so one run of it counts for 30 min at most.
public struct ScreenCaptureBound: Sendable {
    public static let limit: TimeInterval = 30 * 60
    private var pid: pid_t?
    private var since: TimeInterval = 0
    public init() {}

    /// `pid` is the running process, nil when it isn't running. A new pid (or an exit in between) starts a new run.
    public mutating func isActive(pid: pid_t?, now: TimeInterval) -> Bool {
        guard let pid else { self.pid = nil; return false }
        if pid != self.pid { self.pid = pid; since = now }
        return now - since < Self.limit
    }
}

/// Screen-share heuristic (hard reason), polled only while `shouldPoll` (spec §10).
@MainActor public final class SharingSignal: ActivitySignal {
    private let enabled: () -> Bool
    private let shouldPoll: () -> Bool
    private let watched: () -> [String]
    private var bound = ScreenCaptureBound()

    public init(enabled: @escaping () -> Bool, shouldPoll: @escaping () -> Bool, watched: @escaping () -> [String]) {
        self.enabled = enabled; self.shouldPoll = shouldPoll; self.watched = watched
    }

    public func start() {}
    public func stop() {}

    public func contribute(to activity: inout Activity) {
        guard enabled(), shouldPoll() else { return }
        let holders = PowerAssertions.displayHolders(PowerAssertions.snapshot()).compactMap { AppAttribution.bundleID(ofPID: $0.pid) }
        var running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let capturePID = NSRunningApplication.runningApplications(withBundleIdentifier: screenCaptureUIBundleID).first?.processIdentifier
        if !bound.isActive(pid: capturePID, now: ProcessInfo.processInfo.systemUptime) { running.remove(screenCaptureUIBundleID) }
        guard let id = sharingApp(assertionHolders: holders, runningBundleIDs: running, watched: watched()) else { return }
        // The system screenshot tool is nameless: the bare "Sharing" label.
        activity.hardReasons.insert(.sharing(app: id == screenCaptureUIBundleID ? nil : AppAttribution.appName(bundleID: id) ?? id))
    }
}
