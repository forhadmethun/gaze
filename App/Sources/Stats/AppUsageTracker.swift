import AppKit

/// The frontmost app's bundle id, kept from `didActivateApplicationNotification`.
@MainActor final class AppUsageTracker {
    private(set) var frontmost: String? = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    private var observer: NSObjectProtocol? // lives as long as the app

    init() {
        observer = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let id = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { self?.frontmost = id }
        }
    }

}
