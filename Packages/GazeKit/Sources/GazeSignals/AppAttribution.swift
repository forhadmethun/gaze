import AppKit
import Darwin

/// Process → app attribution (spec §7). Mic users are often helper processes; labels and ignore-lists use the resolved app.
public enum AppAttribution {
    /// The resolved app's display name.
    public static func resolve(bundleID: String?, pid: pid_t, frontmostWebKitBrowser: String?, parentOf: (pid_t) -> pid_t?,
                               bundleIDOf: (pid_t) -> String?, nameOf: (String) -> String?) -> String {
        attribute(bundleID: bundleID, pid: pid, frontmostWebKitBrowser: frontmostWebKitBrowser,
                  parentOf: parentOf, bundleIDOf: bundleIDOf, nameOf: nameOf).name
    }

    /// `bundleID` is the app's own id, so ignore-listing the app also covers its helpers.
    static let prefixTable: [(prefix: String, app: String, bundleID: String)] = [
        ("com.apple.WebKit.", "Safari", "com.apple.Safari"), // replaced by the frontmost WebKit browser when known
        ("com.google.Chrome.helper", "Google Chrome", "com.google.Chrome"),
        ("us.zoom.", "zoom.us", "us.zoom.xos"),
        ("com.microsoft.teams2.", "Microsoft Teams", "com.microsoft.teams2"),
    ]

    /// Order: prefix table, then the nearest ancestor below launchd with a named bundle, then the process's own bundle.
    /// `bundleID` is the resolved app's id; ignore-lists match it as well as the raw id.
    static func attribute(bundleID: String?, pid: pid_t, frontmostWebKitBrowser: String?, frontmostWebKitBrowserID: String? = nil,
                          parentOf: (pid_t) -> pid_t?, bundleIDOf: (pid_t) -> String?,
                          nameOf: (String) -> String?) -> (name: String, bundleID: String?) {
        if let bundleID, let hit = prefixTable.first(where: { bundleID.hasPrefix($0.prefix) }) {
            guard hit.prefix == "com.apple.WebKit.", let browser = frontmostWebKitBrowser else { return (hit.app, hit.bundleID) }
            return (browser, frontmostWebKitBrowserID ?? hit.bundleID)
        }
        var seen: Set<pid_t> = [pid]
        var current = pid
        while let parent = parentOf(current), parent > 1, seen.insert(parent).inserted {
            if let id = bundleIDOf(parent), let name = nameOf(id) { return (name, id) }
            current = parent
        }
        if let bundleID, let name = nameOf(bundleID) { return (name, bundleID) }
        return (bundleID ?? "Unknown app", bundleID)
    }

    // MARK: Live lookups

    /// Orion included; Safari web apps and other WebKit shells fall back to "Safari".
    static let webKitBrowsers: Set<String> = ["com.apple.Safari", "com.apple.SafariTechnologyPreview", "com.kagi.kagimacOS"]

    @MainActor static func frontmostWebKitBrowser() -> (name: String, bundleID: String)? {
        guard let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier, webKitBrowsers.contains(id),
              let name = app.localizedName else { return nil }
        return (name, id)
    }

    static func parentPID(_ pid: pid_t) -> pid_t? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return pid_t(info.pbi_ppid)
    }

    static func bundleID(ofPID pid: pid_t) -> String? { NSRunningApplication(processIdentifier: pid)?.bundleIdentifier }

    static func appName(bundleID: String) -> String? {
        if let name = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.localizedName { return name }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID).map { FileManager.default.displayName(atPath: $0.path) }
    }

    /// Live attribution of one process.
    @MainActor static func attribute(bundleID: String?, pid: pid_t) -> (name: String, bundleID: String?) {
        let browser = frontmostWebKitBrowser()
        return attribute(bundleID: bundleID, pid: pid, frontmostWebKitBrowser: browser?.name, frontmostWebKitBrowserID: browser?.bundleID,
                         parentOf: parentPID, bundleIDOf: { AppAttribution.bundleID(ofPID: $0) }, nameOf: appName)
    }
}
