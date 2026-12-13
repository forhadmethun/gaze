import GazeCore
import GazeUI
import os

/// Maps effects to the UI. Toast, cursor pill and sounds arrive in Task 12; until then they are logged.
@MainActor final class EffectRunner {
    private let log = Logger(category: "effects")
    private let panels: BreakPanelController
    weak var engine: Engine?
    /// Called after every run, effects or not: the menu-bar countdown changes each second.
    var onRun: (() -> Void)?

    init(panels: BreakPanelController) { self.panels = panels }

    func run(_ effects: [Effect]) {
        for effect in effects where effect != .persist { // Engine saves on .persist
            switch effect {
            case .startBreak(let info): panels.show(info, model: model(info))
            case .updateBreak(let info): panels.update(info)
            case .endBreak(let outcome): panels.hide(after: outcome)
            default: break
            }
            if case .updateBreak = effect { continue } // once a second: too chatty to log
            log.info("effect \(String(describing: effect), privacy: .public)")
        }
        onRun?()
    }

    /// Emergency exits never depend on the scheduler agreeing: the panels go regardless.
    func forceEmergencyHide() { panels.hide(after: .emergency) }

    private func model(_ info: BreakInfo) -> BreakViewModel {
        // shortcut: fixed copy until Task 17 supplies messages and ideas.
        let model = BreakViewModel(info: info, headline: "Rest your eyes", idea: "Let your gaze settle on something far away.",
                                   snoozeOptions: engine?.settings.snoozeOptions ?? [])
        model.onSkip = { [weak self] in self?.engine?.send(.skip) }
        model.onEndEarly = { [weak self] in self?.engine?.send(.endEarly) }
        model.onSnooze = { [weak self] s in self?.engine?.send(.snooze(s)) }
        model.onEmergency = { [weak self] in self?.engine?.emergencyExit() }
        return model
    }
}
