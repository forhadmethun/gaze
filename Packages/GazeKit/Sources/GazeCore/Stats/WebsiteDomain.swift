import Foundation

/// The registrable-looking host of an http(s) URL, lowercased, one leading `www.` stripped. Never the path, query or port.
/// nil for other schemes, IP literals, `localhost` and empty hosts (spec §10: domains only).
public func siteDomain(fromURL: String) -> String? {
    guard let c = URLComponents(string: fromURL), let scheme = c.scheme?.lowercased(), scheme == "http" || scheme == "https",
          var host = c.host?.lowercased(), !host.isEmpty else { return nil }
    if host.hasSuffix(".") { host.removeLast() }
    if host.hasPrefix("www.") { host.removeFirst(4) }
    let isIPv4 = host.split(separator: ".", omittingEmptySubsequences: false).allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isNumber) }
    guard !host.isEmpty, host != "localhost", !host.contains(":"), !isIPv4 else { return nil }
    return host
}

/// Browsers whose front tab URL Gaze can read with Apple Events. Firefox has no scripting dictionary, so it is not offered.
public let supportedBrowsers: [(id: String, name: String)] = [
    ("com.apple.Safari", "Safari"), ("com.apple.SafariTechnologyPreview", "Safari Technology Preview"), ("com.kagi.kagimacOS", "Orion"),
    ("com.google.Chrome", "Google Chrome"), ("company.thebrowser.Browser", "Arc"), ("com.brave.Browser", "Brave"),
    ("com.microsoft.edgemac", "Microsoft Edge"), ("com.vivaldi.Vivaldi", "Vivaldi"),
]

private let safariFamily: Set = ["com.apple.Safari", "com.apple.SafariTechnologyPreview", "com.kagi.kagimacOS"]

/// The AppleScript that returns the front tab's URL, or nil for an unsupported bundle id.
public func websiteScript(forBundleID id: String) -> String? {
    guard supportedBrowsers.contains(where: { $0.id == id }) else { return nil }
    let target = safariFamily.contains(id) ? "URL of front document" : "URL of active tab of front window"
    // The event gives up after 2 s (error -1712) instead of waiting out the 120 s default on a hung browser or open TCC prompt.
    return "with timeout of 2 seconds\ntell application id \"\(id)\" to get \(target)\nend timeout"
}

public let websitePollInterval: TimeInterval = 5

/// Poll only while a supported, enabled browser is frontmost, the last poll is done and `websitePollInterval` has passed.
public func shouldPollWebsite(frontmost: String?, enabled: Set<String>, inFlight: Bool, sinceLast: TimeInterval) -> Bool {
    guard let frontmost, enabled.contains(frontmost), websiteScript(forBundleID: frontmost) != nil else { return false }
    return !inFlight && sinceLast >= websitePollInterval
}

public enum WebsitePollOutcome: Equatable, Sendable { case domain(String), noDomain, needsPermission }

/// -1743 is "not authorized". Every other error (-600 not running, -1728 no window or tab, ...) just means no domain.
public func websitePollOutcome(url: String?, errorCode: Int?) -> WebsitePollOutcome {
    if errorCode == -1743 { return .needsPermission }
    guard errorCode == nil, let url, let d = siteDomain(fromURL: url) else { return .noDomain }
    return .domain(d)
}

/// The tracker's decisions as a pure state machine on a monotonic clock. The app wrapper only runs the scripts.
public struct WebsitePollState: Sendable {
    public private(set) var needsPermission: Set<String> = []
    private var site: (browser: String, domain: String)?
    private var inFlight = false
    private var lastPoll = -TimeInterval.infinity
    private var lastCompleted = -TimeInterval.infinity
    public init() {}

    /// `poll`: start a script for `frontmost` now. `site`: the domain to credit this tick (nil when unknown, stale or another browser).
    public mutating func tick(frontmost: String?, enabled: Set<String>, now: TimeInterval) -> (poll: Bool, site: (browser: String, domain: String)?) {
        guard let frontmost, enabled.contains(frontmost) else { site = nil; return (false, nil) }
        if site?.browser != frontmost || now - lastCompleted > 2 * websitePollInterval { site = nil }
        let poll = shouldPollWebsite(frontmost: frontmost, enabled: enabled, inFlight: inFlight, sinceLast: now - lastPoll)
        if poll { inFlight = true; lastPoll = now }
        return (poll, site)
    }

    /// A late result (past the 2 s budget) is dropped and forgets the domain.
    public mutating func finish(_ outcome: WebsitePollOutcome, browser: String, late: Bool, now: TimeInterval) {
        inFlight = false
        if late { site = nil; return }
        lastCompleted = now
        switch outcome {
        case .domain(let d): needsPermission.remove(browser); site = (browser, d)
        case .noDomain: needsPermission.remove(browser); site = nil
        case .needsPermission: needsPermission.insert(browser); site = nil
        }
    }

    /// Stats turned off: forget the domain and permission flags.
    public mutating func reset() { site = nil; needsPermission = [] }
}
