import AppKit
import GazeCore

/// Fullscreen app or game (soft reason): a layer-0 window of the frontmost app covering its screen. Polled only while `shouldPoll`.
@MainActor public final class FullscreenSignal: ActivitySignal {
    private let enabled: () -> Bool
    private let shouldPoll: () -> Bool
    /// Bundle id of the frontmost app when its window covers the screen, from this tick's poll. Deep focus reads it.
    public private(set) var fullscreenBundleID: String?

    public init(enabled: @escaping () -> Bool, shouldPoll: @escaping () -> Bool) {
        self.enabled = enabled; self.shouldPoll = shouldPoll
    }

    public func start() {}
    public func stop() {}

    public func contribute(to activity: inout Activity) {
        fullscreenBundleID = nil
        guard shouldPoll(), let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid(),
              Self.coversScreen(pid: app.processIdentifier) else { return }
        fullscreenBundleID = app.bundleIdentifier
        guard enabled() else { return }
        let name = app.localizedName ?? app.bundleIdentifier ?? "App"
        activity.softReasons.insert(Self.isGame(app.bundleURL) ? .game(app: name) : .fullscreen(app: name))
    }

    private static func coversScreen(pid: pid_t) -> Bool {
        guard let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]],
              let primaryHeight = NSScreen.screens.first?.frame.height else { return false }
        return list.contains { w in
            guard (w[kCGWindowOwnerPID as String] as? pid_t) == pid, (w[kCGWindowLayer as String] as? Int) == 0,
                  let dict = w[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dict) else { return false }
            // The window's screen: the one containing its centre (converted to AppKit space).
            let centre = CGPoint(x: bounds.midX, y: primaryHeight - bounds.midY)
            guard let screen = NSScreen.screens.first(where: { $0.frame.contains(centre) }) else { return false }
            return WindowGeometry.coversScreen(windowCG: bounds, screenFrame: screen.frame, safeAreaTop: screen.safeAreaInsets.top,
                                               primaryScreenHeight: primaryHeight)
        }
    }

    private static func isGame(_ url: URL?) -> Bool {
        guard let url, let category = Bundle(url: url)?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String else { return false }
        return category.contains("games")
    }
}
