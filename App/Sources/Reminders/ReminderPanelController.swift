import AppKit
import GazeCore
import GazeUI

/// The reminder cards: a non-activating overlay at the top centre of the pointer's screen. Hidden while a break shows;
/// an appearance that arrives meanwhile is queued and shown when the break hides.
@MainActor final class ReminderPanelController {
    private var stack = ReminderStack()
    private var settings = ReminderSettings()
    private var pendingSound: (() -> Void)? // the first queued appearance's sound
    private var hideTask: Task<Void, Never>?
    private lazy var hosting: FirstMouseHostingView<ReminderView> = {
        let h = FirstMouseHostingView(rootView: view())
        h.sizingOptions = [.intrinsicContentSize] // measure only: the panel frame is ours, the view must not resize the window
        return h
    }()
    private lazy var panel: NSPanel = {
        let p = makeOverlayPanel(content: hosting)
        p.sharingType = .none // never in a screen recording or share
        return p
    }()

    private func view() -> ReminderView {
        ReminderView(reminders: stack.cards, folded: stack.folded, ripple: settings.ripple, onTick: { [weak self] id in self?.mutate { $0.dismiss(id) } },
                     onExpand: { [weak self] id in self?.mutate { $0.expand(id) } })
    }

    /// `sound` runs only when the card actually shows (now, or after the break that held it).
    func show(_ appearance: ReminderAppearance, settings: ReminderSettings, sound: (() -> Void)? = nil) {
        self.settings = settings
        let new = settings.all.filter { appearance.ids.contains($0.id) }
        if stack.show(new) {
            sound?()
            armHide(new)
            render()
        } else if !new.isEmpty, pendingSound == nil {
            pendingSound = sound
        }
    }

    /// A break panel shows: nothing may sit above it. Sticky cards and queued reminders come back when it ends.
    func setBreakShowing(_ on: Bool) {
        let released = stack.setBreakShowing(on)
        if on { hideTask?.cancel() }
        if !on {
            if released { pendingSound?(); armHide(stack.cards) }
            pendingSound = nil
        }
        render()
    }

    private func mutate(_ change: (inout ReminderStack) -> Void) { change(&stack); render() }

    private func armHide(_ shown: [Reminder]) {
        hideTask?.cancel()
        guard shown.contains(where: { !$0.stayUntilTicked }) else { return }
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            self?.mutate { $0.expireNonSticky() }
        }
    }

    private func render() {
        guard !stack.breakShowing, !stack.isEmpty else {
            guard panel.isVisible else { return }
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.25; panel.animator().alphaValue = 0 }, completionHandler: { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.stack.breakShowing || self.stack.isEmpty else { return }
                    self.panel.orderOut(nil)
                }
            })
            return
        }
        hosting.rootView = view()
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.intrinsicContentSize
        hosting.setFrameSize(size)
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        panel.ignoresMouseEvents = !(stack.cards.contains { $0.stayUntilTicked } || !stack.folded.isEmpty)
        panel.setFrame(NSRect(x: area.midX - size.width / 2, y: area.maxY - 12 - size.height, width: size.width, height: size.height), display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless() // never makeKey: the user's app keeps focus
    }
}
