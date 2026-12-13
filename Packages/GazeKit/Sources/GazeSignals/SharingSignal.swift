import AppKit
import GazeCore

public let screenCaptureUIBundleID = "com.apple.screencaptureui"

/// The first watched id holding a display-sleep assertion, else `screencaptureui` if running, else nil (spec §7 sharing).
public func sharingApp(assertionHolders: [String], runningBundleIDs: Set<String>, watched: [String]) -> String? {
    watched.first(where: assertionHolders.contains) ?? (runningBundleIDs.contains(screenCaptureUIBundleID) ? screenCaptureUIBundleID : nil)
}

/// Screen-share heuristic (hard reason), polled only while `shouldPoll` (spec §10).
@MainActor public final class SharingSignal: ActivitySignal {
    private let enabled: () -> Bool
    private let shouldPoll: () -> Bool
    private let watched: () -> [String]

    public init(enabled: @escaping () -> Bool, shouldPoll: @escaping () -> Bool, watched: @escaping () -> [String]) {
        self.enabled = enabled; self.shouldPoll = shouldPoll; self.watched = watched
    }

    public func start() {}
    public func stop() {}

    public func contribute(to activity: inout Activity) {
        guard enabled(), shouldPoll() else { return }
        let holders = PowerAssertions.displayHolders(PowerAssertions.snapshot()).compactMap { AppAttribution.bundleID(ofPID: $0.pid) }
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        guard let id = sharingApp(assertionHolders: holders, runningBundleIDs: running, watched: watched()) else { return }
        activity.hardReasons.insert(.sharing(app: AppAttribution.appName(bundleID: id) ?? id))
    }
}
