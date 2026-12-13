import AppKit
import GazeCore
import GazeUI
import os

/// One `BreakPanel` per screen (or only the mouse's screen), rebuilt when displays change. Never activates Gaze.
@MainActor final class BreakPanelController {
    private let watchdog: Watchdog
    private let log = Logger(category: "panels")
    var showOnAllDisplays: () -> Bool = { true }
    private var panels: [BreakPanel] = []
    private var model: BreakViewModel?
    private var generation = 0 // a newer show/hide cancels a pending fade-out
    /// Split-the-screen stills by display, for the panels built when the captures return.
    private var stills: [CGDirectDisplayID: CGImage] = [:]
    private var capturing = false // panels wait for the stills; a screen change meanwhile must not build them early

    init(watchdog: Watchdog) {
        self.watchdog = watchdog
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }
    }

    /// `skipCapture`: the Mac is about to lock, so a still of the screen would be wasted (and the async path delays the panels).
    func show(_ info: BreakInfo, model: BreakViewModel, skipCapture: Bool = false) {
        generation += 1
        removePanels()
        model.info = info
        self.model = model
        watchdog.overlayShown(maxLifetime: info.total + 60)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: BreakView.announcement(total: info.total), .priority: NSAccessibilityPriorityLevel.high.rawValue])
        // The preflight never prompts; without permission no ScreenCaptureKit call is made and the texture shows.
        guard !skipCapture, case .split = model.appearance.background else { return rebuildForScreens() }
        guard CGPreflightScreenCaptureAccess() else {
            log.info("split break without Screen Recording permission: texture only, no capture")
            return rebuildForScreens()
        }
        // No panel before the captures: they must not be in the stills. A break ended meanwhile drops the result.
        let gen = generation, displays = targetScreens().screens.compactMap(\.displayID)
        capturing = true
        Task { @MainActor [weak self] in
            let stills = await SplitCaptureCoordinator(capturer: SCKCapturer()).captures(for: displays)
            guard let self, gen == generation, self.model != nil else { return }
            capturing = false
            self.stills = stills
            log.info("split break: \(stills.count, privacy: .public) of \(displays.count, privacy: .public) displays captured")
            rebuildForScreens()
        }
    }

    func update(_ info: BreakInfo) { model?.info = info }

    /// A finished break: "Welcome back" for 2 s, then a 0.4 s fade. Anything else: gone at once. Idempotent.
    /// Guarded on the model too: a break shown while no screen existed has no panels but must still end.
    func hide(after outcome: BreakOutcome) {
        guard model != nil || !panels.isEmpty else { return }
        generation += 1
        guard BreakView.showsWelcomeBack(after: outcome), !panels.isEmpty else { return removePanels() }
        let gen = generation
        model?.welcomeBack = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard let self, gen == generation else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.4
                for p in panels { p.animator().alphaValue = 0 }
            }, completionHandler: nil)
            // A fixed deadline, so the panels go even if the fade's completion never fires. Removal is idempotent.
            try? await Task.sleep(for: .seconds(0.5))
            if gen == generation { removePanels() }
        }
    }

    private func removePanels() {
        for p in panels { p.close() }
        panels = []
        model = nil // a later screen change must not bring the break back
        stills = [:]
        capturing = false
        watchdog.overlayHidden()
    }

    private func screensChanged() {
        guard !capturing else { return } // the build after the captures covers the new screens
        stills = [:] // rebuilt mid-break: texture only
        rebuildForScreens()
    }

    /// Covers the current screens. Keeps the model, so the countdown carries on.
    private func rebuildForScreens() {
        guard let model else { return }
        let alpha = panels.first?.alphaValue ?? 1
        for p in panels { p.close() }
        let (screens, mouse) = targetScreens()
        panels = screens.map { screen in
            let p = BreakPanel(screen: screen, model: model, still: screen.displayID.flatMap { stills[$0] })
            p.alphaValue = alpha
            if screen == mouse { p.makeKeyAndOrderFront(nil) } else { p.orderFrontRegardless() }
            return p
        }
    }

    private func targetScreens() -> (screens: [NSScreen], mouse: NSScreen?) {
        let mouse = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        return (showOnAllDisplays() ? NSScreen.screens : [mouse].compactMap { $0 }, mouse)
    }
}
