import AppKit
import GazeCore
import GazeUI
import os
import SwiftUI

/// First-run welcome window. Closing it, by Start or the red button, counts as done so it never nags.
@MainActor final class OnboardingWindowController: NSObject, NSWindowDelegate {
    static let shared = OnboardingWindowController()
    weak var engine: Engine?
    private var window: NSWindow?
    private let log = Logger(category: "onboarding")

    /// The user asked for this (first run or About), so activating is allowed. Normal window level keeps a break panel above it.
    func show() {
        guard let engine else { return }
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 460),
                             styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "Welcome to Gaze"
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isOpaque = false
            w.backgroundColor = .clear
            w.isReleasedWhenClosed = false
            w.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            w.delegate = self
            let hasNotch = NSScreen.screens.contains { $0.safeAreaInsets.top > 0 }
            w.contentViewController = NSHostingController(rootView: OnboardingView(
                preset: engine.settings.normalizedPreset().preset, hasNotch: hasNotch,
                choose: { [weak self] id in
                    guard let engine = self?.engine else { return }
                    SettingsWindowController.shared.flush() // keep a pending Settings edit
                    var s = engine.settings
                    s.applyPreset(id)
                    engine.update(settings: s) // same path as Settings: saves and re-applies
                },
                tryBreak: { [weak self] in self?.engine?.send(.customBreak(5, .demo)) },
                start: { [weak self] in self?.window?.close() }))
            w.setContentSize(NSSize(width: 560, height: 460))
            w.center()
            window = w
        }
        log.info("onboarding window shown")
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless() // macOS may refuse the activation (cooperative activation); still bring the window above other apps
    }

    func windowWillClose(_ notification: Notification) {
        window = nil // a fresh view next time, back on card 1
        guard let engine, !engine.settings.onboardingDone else { return }
        SettingsWindowController.shared.flush() // keep a pending Settings edit
        var s = engine.settings
        s.onboardingDone = true
        engine.update(settings: s)
    }
}
