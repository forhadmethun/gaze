import AppKit
import GazeCore
import GazeUI
import os

/// The reminder cards: a non-activating overlay at the top centre of the pointer's screen. Hidden while a break shows.
@MainActor final class ReminderPanelController {
    private var cards: [Reminder] = []
    private var folded: [Reminder] = [] // sticky cards that a newer appearance pushed aside
    private var breakShowing = false
    private var hideTask: Task<Void, Never>?
    private lazy var hosting = FirstMouseHostingView(rootView: view())
    private lazy var panel: NSPanel = {
        let p = makeOverlayPanel(content: hosting)
        p.sharingType = .none // never in a screen recording or share
        return p
    }()

    private func view() -> ReminderView {
        ReminderView(reminders: cards, folded: folded, onTick: { [weak self] id in self?.dismiss(id) },
                     onExpand: { [weak self] id in self?.expand(id) })
    }

    func show(_ appearance: ReminderAppearance, settings: ReminderSettings) {
        let new = settings.all.filter { appearance.ids.contains($0.id) }
        guard !breakShowing, !new.isEmpty else { return }
        for c in cards where c.stayUntilTicked && !new.contains(where: { $0.id == c.id }) && !folded.contains(where: { $0.id == c.id }) {
            folded.append(c)
        }
        folded.removeAll { f in new.contains { $0.id == f.id } }
        cards = new
        hideTask?.cancel()
        if new.contains(where: { !$0.stayUntilTicked }) {
            hideTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(8))
                guard !Task.isCancelled, let self else { return }
                cards.removeAll { !$0.stayUntilTicked }
                render()
            }
        }
        render()
    }

    /// A break panel shows: nothing may sit above it. Sticky cards come back when it ends.
    func setBreakShowing(_ on: Bool) {
        breakShowing = on
        if on { hideTask?.cancel(); cards.removeAll { !$0.stayUntilTicked } }
        render()
    }

    private func dismiss(_ id: UUID) {
        cards.removeAll { $0.id == id }
        folded.removeAll { $0.id == id }
        render()
    }

    private func expand(_ id: UUID) {
        guard let r = folded.first(where: { $0.id == id }) else { return }
        folded.removeAll { $0.id == id }
        cards.append(r)
        render()
    }

    private func render() {
        guard !breakShowing, !(cards.isEmpty && folded.isEmpty) else {
            guard panel.isVisible else { return }
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; panel.animator().alphaValue = 0 }, completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.breakShowing || (self.cards.isEmpty && self.folded.isEmpty) else { return }
                    self.panel.orderOut(nil)
                }
            })
            return
        }
        hosting.rootView = view()
        hosting.layoutSubtreeIfNeeded()
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        let size = hosting.fittingSize
        panel.ignoresMouseEvents = !(cards.contains { $0.stayUntilTicked } || !folded.isEmpty)
        panel.setFrame(NSRect(x: area.midX - size.width / 2, y: area.maxY - 12 - size.height, width: size.width, height: size.height), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless() // never makeKey: the user's app keeps focus
    }
}
