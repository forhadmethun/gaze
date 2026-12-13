import Foundation
import GazeCore
import os

/// Reads the front tab's domain of an enabled browser every 5 s, only while that browser is frontmost (spec §10 exception).
/// One serial queue runs the scripts: a hung `NSAppleScript` can't be cancelled, so no new poll starts until it returns.
@MainActor final class WebsiteTracker {
    private static let log = Logger(category: "websites")
    private static let budget: TimeInterval = 2
    private let queue = DispatchQueue(label: "dev.gaze.website-poll")
    private var inFlight = false
    private var lastPoll = -TimeInterval.infinity
    private var current: (browser: String, domain: String)?
    /// Browsers whose last poll was refused (-1743); the Stats page shows "Needs permission".
    private(set) var needsPermission: Set<String> = []

    /// Call once per Engine tick. Returns the site to credit this tick: the last domain seen, until the browser loses focus.
    func tick(frontmost: String?, enabled: Set<String>, mono: TimeInterval) -> (browser: String, domain: String)? {
        guard let frontmost, enabled.contains(frontmost) else { current = nil; return nil }
        if current?.browser != frontmost { current = nil }
        if shouldPollWebsite(frontmost: frontmost, enabled: enabled, inFlight: inFlight, sinceLast: mono - lastPoll),
           let source = websiteScript(forBundleID: frontmost) {
            poll(source, browser: frontmost, mono: mono)
        }
        return current
    }

    private func poll(_ source: String, browser: String, mono: TimeInterval) {
        inFlight = true
        lastPoll = mono
        let started = Date()
        queue.async { [weak self] in
            var error: NSDictionary?
            let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
            let code = (error?["NSAppleScriptErrorNumber"] as? NSNumber)?.intValue
            let outcome = websitePollOutcome(url: result?.stringValue, errorCode: code ?? (result == nil ? -1 : nil))
            Task { @MainActor in self?.finish(outcome, browser: browser, late: Date().timeIntervalSince(started) > Self.budget) }
        }
    }

    private func finish(_ outcome: WebsitePollOutcome, browser: String, late: Bool) {
        inFlight = false
        if late { Self.log.info("website poll timed out for \(browser, privacy: .public); dropped"); return }
        switch outcome {
        case .domain(let d): needsPermission.remove(browser); current = (browser, d)
        case .noDomain: needsPermission.remove(browser); current = nil
        case .needsPermission: needsPermission.insert(browser); current = nil
        }
    }
}
