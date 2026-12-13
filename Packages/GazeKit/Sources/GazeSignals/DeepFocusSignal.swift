import AppKit
import GazeCore

/// Deep-focus apps (soft reason), from `NSWorkspace` launch/terminate/activate notifications.
/// The foreground + fullscreen mode uses `FullscreenSignal`'s poll for this tick, so it must run after that signal.
@MainActor public final class DeepFocusSignal: ActivitySignal {
    private let enabled: () -> Bool
    private let apps: () -> [DeepFocusApp]
    private let fullscreenBundleID: () -> String?
    private var running: [String: String] = [:] // bundle id → name
    private var frontmost: String?
    private var observers: [NSObjectProtocol] = []

    public init(enabled: @escaping () -> Bool, apps: @escaping () -> [DeepFocusApp], fullscreenBundleID: @escaping () -> String?) {
        self.enabled = enabled; self.apps = apps; self.fullscreenBundleID = fullscreenBundleID
    }

    public func start() {
        guard observers.isEmpty else { return }
        let ws = NSWorkspace.shared
        for app in ws.runningApplications { if let id = app.bundleIdentifier { running[id] = app.localizedName ?? id } }
        frontmost = ws.frontmostApplication?.bundleIdentifier
        let center = ws.notificationCenter
        let names: [Notification.Name] = [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
                                          NSWorkspace.didActivateApplicationNotification]
        observers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let id = app?.bundleIdentifier, label = app?.localizedName
                MainActor.assumeIsolated { self?.handle(name, id: id, name: label) }
            }
        }
    }

    public func stop() {
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers = []
    }

    public func contribute(to activity: inout Activity) {
        guard enabled() else { return }
        let fullscreen = frontmost != nil && fullscreenBundleID() == frontmost
        for name in Self.focusApps(apps(), running: running, frontmost: frontmost, frontmostFullscreen: fullscreen) {
            activity.softReasons.insert(.deepFocus(app: name))
        }
    }

    private func handle(_ note: Notification.Name, id: String?, name: String?) {
        guard let id else { return }
        switch note {
        case NSWorkspace.didLaunchApplicationNotification: running[id] = name ?? id
        case NSWorkspace.didTerminateApplicationNotification: running[id] = nil; if frontmost == id { frontmost = nil }
        default: frontmost = id; running[id] = running[id] ?? name ?? id
        }
    }

    nonisolated static func focusApps(_ apps: [DeepFocusApp], running: [String: String], frontmost: String?,
                                      frontmostFullscreen: Bool) -> [String] {
        apps.compactMap { app in
            guard let name = running[app.bundleID] else { return nil }
            switch app.mode {
            case .open: return name
            case .foreground: return frontmost == app.bundleID ? name : nil
            case .foregroundFullscreen: return frontmost == app.bundleID && frontmostFullscreen ? name : nil
            }
        }
    }
}
