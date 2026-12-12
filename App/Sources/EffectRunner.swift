import GazeCore
import os

/// Maps effects to the UI. Panels and sounds arrive in Tasks 10 and 12; until then they are logged.
@MainActor final class EffectRunner {
    private let log = Logger(subsystem: "dev.gaze.Gaze", category: "effects")
    /// Called after every run, effects or not: the menu-bar countdown changes each second.
    var onRun: (() -> Void)?

    func run(_ effects: [Effect]) {
        for effect in effects where effect != .persist { // Engine saves on .persist
            log.info("effect \(String(describing: effect), privacy: .public)")
        }
        onRun?()
    }
}
