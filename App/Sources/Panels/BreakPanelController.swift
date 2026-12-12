import AppKit
import GazeCore
import GazeUI

/// One `BreakPanel` per screen (or only the mouse's screen), rebuilt when displays change. Never activates Gaze.
@MainActor final class BreakPanelController {
    private let watchdog: Watchdog
    var showOnAllDisplays: () -> Bool = { true }
    private var panels: [BreakPanel] = []
    private var model: BreakViewModel?
    private var generation = 0 // a newer show/hide cancels a pending fade-out

    init(watchdog: Watchdog) {
        self.watchdog = watchdog
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuildForScreens() }
        }
    }

    func show(_ info: BreakInfo, model: BreakViewModel) {
        generation += 1
        removePanels()
        model.info = info
        self.model = model
        watchdog.overlayShown(maxLifetime: info.total + 60)
        rebuildForScreens()
        let n = Int(info.total.rounded())
        let length = n < 60 ? "\(n) seconds" : "\(n / 60) minutes"
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: "Break started, \(length)", .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    func update(_ info: BreakInfo) { model?.info = info }

    /// Animated: "Welcome back" for 2 s, then a 0.4 s fade. Not animated (emergency): gone at once.
    func hide(animated: Bool) {
        guard !panels.isEmpty else { return }
        generation += 1
        guard animated else { return removePanels() }
        let gen = generation
        model?.welcomeBack = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self, gen == generation else { return }
            await NSAnimationContext.runAnimationGroup { ctx in // returns when the fade completes
                ctx.duration = 0.4
                for p in panels { p.animator().alphaValue = 0 }
            }
            if gen == generation { removePanels() }
        }
    }

    private func removePanels() {
        for p in panels { p.close() }
        panels = []
        model = nil // a later screen change must not bring the break back
        watchdog.overlayHidden()
    }

    /// Covers the current screens. Keeps the model, so the countdown carries on.
    private func rebuildForScreens() {
        guard let model else { return }
        let alpha = panels.first?.alphaValue ?? 1
        for p in panels { p.close() }
        let mouse = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        let screens = showOnAllDisplays() ? NSScreen.screens : [mouse].compactMap { $0 }
        panels = screens.map { screen in
            let p = BreakPanel(screen: screen, model: model)
            p.alphaValue = alpha
            if screen == mouse { p.makeKeyAndOrderFront(nil) } else { p.orderFrontRegardless() }
            return p
        }
    }
}
