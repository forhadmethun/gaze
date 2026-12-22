import AppKit
import GazeCore
import GazeUI
import os

/// Maps effects to the UI. Sounds are played by the Engine (it knows the mute state); here they are only logged.
@MainActor final class EffectRunner {
    private let log = Logger(category: "effects")
    private let panels: BreakPanelController
    private let toast = ToastPanelController()
    private let cursor = CursorPillController()
    let reminders = ReminderPanelController()
    private var toastFullUntil: TimeInterval? // mono end of the 10 s card
    private var toastAutoHidden = false // the card timed out in this warning: quiet until T−15
    private var toastsShown = 0
    private var breakToken = 0 // changes at every break start and end, so a late folder pick can tell it is stale
    private var plannedPrompt: PlannedPrompt?
    private var overtime: (minutes: Int, until: TimeInterval)?
    private var note: (text: String, until: Date)?
    private let pickerStore = PickerStore(directory: Paths.support)
    private lazy var picker = pickerStore.load()
    weak var engine: Engine?
    /// The quotes fetched so far. Reads memory only: a break never waits for the network.
    var onlineQuotes: () -> [Encouragement] = { [] }
    /// Called after every run, effects or not: the menu-bar countdown changes each second.
    var onRun: (() -> Void)?

    init(panels: BreakPanelController) {
        self.panels = panels
        // While the warning is a planned one, Start now starts that planned break.
        toast.model.onStartNow = { [weak self] in
            guard let engine = self?.engine else { return }
            engine.send(plainBreakCommand(.startBreakNow, plannedWarning: engine.scheduler.plannedWarning?.id))
        }
        toast.model.onSnooze = { [weak self] s in self?.engine?.send(.snooze(s)) } // hidden during a planned heads-up (canSnooze)
        toast.model.onPromptStart = { [weak self] in self?.engine?.send(.plannedStart($0)) }
        toast.model.onPromptSnooze = { [weak self] in self?.engine?.send(.plannedSnooze($0)) }
        toast.model.onPromptSkip = { [weak self] in self?.engine?.send(.plannedSkipToday($0)) }
    }

    func run(_ effects: [Effect]) {
        toast.pin = engine?.settings.toastScreen ?? .active
        reminders.pin = toast.pin
        for effect in effects where effect != .persist { // Engine saves on .persist
            switch effect {
            case .startBreak(let info): breakToken += 1; plannedPrompt = nil; reminders.setBreakShowing(true); panels.show(info, model: model(info), skipCapture: effects.contains(.lockScreen)) // no prompt over a break
            case .updateBreak(let info): panels.update(info)
            case .endBreak(let outcome): breakToken += 1; panels.hide(after: outcome); reminders.setBreakShowing(false)
            case .lockScreen: MacLocker.lock() // after `.startBreak` in the batch, so the panels are already up
            case .showToast(let kind, let n): showToast(kind, secondsLeft: n)
            case .showPlannedPrompt(let p): showPrompt(p)
            case .hidePlannedPrompt: plannedPrompt = nil
            case .hideToast: toastFullUntil = nil; toastAutoHidden = false
            case .hideCountdown: toastAutoHidden = false // back to warning without a new card: show the compact pill
            case .overtimeNudge(let m): overtime = (m, Engine.mono() + 8)
            default: break // countdown and hold-off are drawn from the final state below, so a hide+show batch never flickers
            }
            if case .updateBreak = effect { continue } // once a second: too chatty to log
            log.info("effect \(String(describing: effect), privacy: .public)")
        }
        updateWarningUI()
        onRun?()
    }

    /// The "finished while you were away" note: shown at the toast spot until it times out.
    func showNote(_ text: String, for seconds: TimeInterval) {
        note = (text, Date().addingTimeInterval(seconds))
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        updateWarningUI()
    }

    private func showToast(_ kind: BreakKind, secondsLeft n: Int) {
        toastFullUntil = Engine.mono() + 10
        toastAutoHidden = false
        toast.model.line = ToastView.line(from: engine?.settings.content.toastLines ?? [], index: toastsShown)
        toastsShown += 1
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: ToastView.announcement(kind: kind, secondsLeft: n),
                                        .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }

    private func showPrompt(_ p: PlannedPrompt) {
        plannedPrompt = p
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: ToastView.promptAnnouncement(p),
                                        .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    /// Toast and cursor pill follow the scheduler state each run, not only effects (a missed showToast still warns).
    private func updateWarningUI() {
        guard let engine else { return }
        let now = Engine.mono(), kind = engine.scheduler.warningKind
        // A planned heads-up lives outside `state` (Task 5): present it as the matching warning state.
        var state = engine.scheduler.state
        if let w = engine.scheduler.plannedWarning { state = w.holdingOff ? .holdingOff : w.countdown ? .countdown(w.secondsLeft) : .warning(secondsLeft: w.secondsLeft) }
        if let until = toastFullUntil, now >= until { toastFullUntil = nil; toastAutoHidden = true }
        if let o = overtime, now >= o.until { overtime = nil }
        if let n = note, Date() >= n.until { note = nil }
        let m = toast.model
        // Assign only on change: every @Observable write invalidates the view, and this runs once a second.
        func set<T: Equatable>(_ key: ReferenceWritableKeyPath<ToastModel, T>, _ value: T) { if m[keyPath: key] != value { m[keyPath: key] = value } }
        let mode = ToastMode.derive(state: state, fullShowing: toastFullUntil != nil, autoHidden: toastAutoHidden, overtime: overtime?.minutes,
                                  plannedPrompt: plannedPrompt, note: note?.text)
        if case .overtime = mode {} else { overtime = nil } // a state change (break, hard reason) drops the nudge for good
        set(\.mode, mode)
        if case .warning(let n) = state { set(\.secondsLeft, n) } else if case .countdown(let n) = state { set(\.secondsLeft, n) }
        set(\.kind, kind)
        set(\.warnLead, engine.warnLead)
        set(\.snoozeOptions, engine.settings.snoozeOptions)
        set(\.canSnooze, engine.scheduler.snoozesRemaining > 0 && engine.scheduler.plannedWarning == nil) // a planned heads-up snoozes only from its prompt
        toast.refresh()
        switch state {
        case .countdown(let n): cursor.show(kind: kind, count: n)
        case .holdingOff: cursor.show(kind: kind, count: nil)
        default: cursor.hide()
        }
    }

    /// Emergency exits never depend on the scheduler agreeing: the panels go regardless.
    func forceEmergencyHide() { breakToken += 1; panels.hide(after: .emergency); reminders.setBreakShowing(false) }

    private func model(_ info: BreakInfo) -> BreakViewModel {
        // One headline, idea and encouraging line per break, shared by every screen.
        var rng = SystemRandomNumberGenerator()
        let content = engine?.settings.content ?? .default
        let pick = picker.next(kind: info.kind, content: content, rng: &rng)
        let line = picker.nextEncouragement(content: content, online: onlineQuotes(), rng: &rng)
        do { try pickerStore.save(picker) } catch { log.error("picker save failed: \(error.localizedDescription, privacy: .public)") }
        let model = BreakViewModel(info: info, headline: pick.headline, idea: pick.idea,
                                   snoozeOptions: engine?.settings.snoozeOptions ?? [])
        model.encouragement = line
        if let a = engine?.settings.appearance {
            model.appearance = a
            if case .folder = a.background {
                // The listing can block (offline mount, permission prompt): start on slate, swap in one image when found.
                // One pick per break, shared by every screen; a result after the break ended is dropped.
                model.appearance.background = .gradient(.slate)
                let token = breakToken, choice = a.background
                Task { [weak self, weak model] in
                    let picked = await Task.detached { choice.resolvedForBreak() }.value
                    guard let self, let model, token == breakToken else { return }
                    model.appearance.background = picked
                }
            }
        }
        model.onSkip = { [weak self] in self?.engine?.send(.skip) }
        model.onEndEarly = { [weak self] in self?.engine?.send(.endEarly) }
        model.onSnooze = { [weak self] s in self?.engine?.send(.snooze(s)) }
        model.onEmergency = { [weak self] in self?.engine?.emergencyExit() }
        return model
    }
}
