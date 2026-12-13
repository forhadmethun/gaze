import Foundation

/// The registrable-looking host of an http(s) URL, lowercased, one leading `www.` stripped. Never the path, query or port.
/// nil for other schemes, IP literals, `localhost` and empty hosts (spec §10: domains only).
public func siteDomain(fromURL: String) -> String? {
    guard let c = URLComponents(string: fromURL), let scheme = c.scheme?.lowercased(), scheme == "http" || scheme == "https",
          var host = c.host?.lowercased(), !host.isEmpty else { return nil }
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
    return #"tell application id "\#(id)" to get \#(target)"#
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
