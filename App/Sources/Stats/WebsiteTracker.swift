import Foundation
import GazeCore
import os

/// Runs the scripts for `WebsitePollState` (the decisions live there, in GazeCore). One serial queue: a hung
/// `NSAppleScript` can't be cancelled, so the state machine starts no new poll until it returns.
@MainActor final class WebsiteTracker {
    private static let log = Logger(category: "websites")
    private static let budget: TimeInterval = 2
    private let queue = DispatchQueue(label: "dev.gaze.website-poll")
    private var state = WebsitePollState()
    /// Browsers whose last poll was refused (-1743); the Stats page shows "Needs permission".
    var needsPermission: Set<String> { state.needsPermission }

    /// Call once per Engine tick. Returns the site to credit this tick.
    func tick(frontmost: String?, enabled: Set<String>, mono: TimeInterval) -> (browser: String, domain: String)? {
        let r = state.tick(frontmost: frontmost, enabled: enabled, now: mono)
        if r.poll, let frontmost, let source = websiteScript(forBundleID: frontmost) { poll(source, browser: frontmost) }
        return r.site
    }

    func reset() { state.reset() }

    private func poll(_ source: String, browser: String) {
        let started = MonoClock.now()
        queue.async { [weak self] in
            var error: NSDictionary?
            let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
            let code = (error?["NSAppleScriptErrorNumber"] as? NSNumber)?.intValue
            let outcome = websitePollOutcome(url: result?.stringValue, errorCode: code ?? (result == nil ? -1 : nil))
            Task { @MainActor in
                guard let self else { return }
                let now = MonoClock.now(), late = now - started > Self.budget
                if late { Self.log.info("website poll for \(browser, privacy: .public) timed out; dropped") }
                self.state.finish(outcome, browser: browser, late: late, now: now)
            }
        }
    }
}
