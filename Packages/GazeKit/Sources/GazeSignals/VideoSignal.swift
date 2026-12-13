import AppKit
import GazeCore

/// Video (soft reason): display-sleep assertions, polled only while `shouldPoll` (spec §10).
@MainActor public final class VideoSignal: ActivitySignal {
    private let enabled: () -> Bool
    private let shouldPoll: () -> Bool
    private let ignore: () -> [String]
    private let frontmostOnly: () -> Bool

    public init(enabled: @escaping () -> Bool, shouldPoll: @escaping () -> Bool, ignore: @escaping () -> [String],
                frontmostOnly: @escaping () -> Bool) {
        self.enabled = enabled; self.shouldPoll = shouldPoll; self.ignore = ignore; self.frontmostOnly = frontmostOnly
    }

    public func start() {}
    public func stop() {}

    public func contribute(to activity: inout Activity) {
        guard enabled(), shouldPoll() else { return }
        let holders = PowerAssertions.displayHolders(PowerAssertions.copyByProcess())
        guard !holders.isEmpty else { return }
        let app = PowerAssertions.videoApp(holders: holders, ignore: ignore(), ownPID: getpid(),
                                           frontmostPID: NSWorkspace.shared.frontmostApplication?.processIdentifier,
                                           frontmostOnly: frontmostOnly(), resolve: Self.resolve)
        if let app { activity.softReasons.insert(.video(app: app)) }
    }

    /// XPC helpers (WebKit) are not `NSRunningApplication`s; their process name is the bundle id, which the prefix table matches.
    private static func resolve(_ holder: PowerAssertions.Holder) -> (app: String, bundleID: String?, ownerPID: pid_t) {
        let raw = AppAttribution.bundleID(ofPID: holder.pid) ?? (holder.processName.isEmpty ? nil : holder.processName)
        let app = AppAttribution.attribute(bundleID: raw, pid: holder.pid)
        let owner = app.bundleID.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first?.processIdentifier }
        return (app.name, app.bundleID, owner ?? holder.pid)
    }
}
