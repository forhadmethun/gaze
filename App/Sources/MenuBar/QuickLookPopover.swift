import AppKit
import GazeCore
import GazeUI
import SwiftUI

/// Left-click popover, transient, 340 pt wide (QuickLookView sets the width).
@MainActor final class QuickLookPopover {
    private let engine: Engine
    private let openSettings: () -> Void
    private let popover = NSPopover()
    private lazy var host = NSHostingController(rootView: QuickLookView(model: model()))

    init(engine: Engine, openSettings: @escaping () -> Void) {
        self.engine = engine
        self.openSettings = openSettings
        popover.behavior = .transient
    }

    func toggle(relativeTo button: NSStatusBarButton) {
        if popover.isShown { return popover.performClose(nil) }
        host.rootView = QuickLookView(model: model())
        popover.contentViewController = host
        // Not a break: activating lets the transient popover take key and close on an outside click.
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    func refresh() {
        if popover.isShown { host.rootView = QuickLookView(model: model()) }
    }

    private func model() -> QuickLookModel {
        let actions = QuickLookActions(
            send: { [weak self] c in self?.engine.send(c) },
            openSettings: { [weak self] in self?.popover.performClose(nil); self?.openSettings() },
            quit: { NSApp.terminate(nil) })
        let day = engine.recorder.today
        let chips = QuickLookChips(screenTime: day.screenTime, breaks: day.taken + day.natural + day.plannedTaken, score: engine.recorder.todayScore)
        return QuickLookModel(scheduler: engine.scheduler, interval: engine.workInterval,
                              snoozeOptions: engine.settings.snoozeOptions, chips: chips, actions: actions)
    }
}
