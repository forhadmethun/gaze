import AppIntents
import GazeSignals
import os

enum FocusMode: String, AppEnum {
    case noChange, pause, stop

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Gaze Mode")
    static let caseDisplayRepresentations: [FocusMode: DisplayRepresentation] = [
        .noChange: "No change", .pause: "Pause Gaze", .stop: "Stop Gaze",
    ]
}

struct GazeFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Set Gaze Mode"
    static let description: IntentDescription? = "Pause or stop Gaze while this Focus is on."

    @Parameter(title: "Mode", default: .noChange)
    var mode: FocusMode

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: FocusMode.caseDisplayRepresentations[mode]?.title ?? "Gaze")
    }

    @MainActor func perform() async throws -> some IntentResult {
        Logger(category: "intents").info("focus filter mode=\(mode.rawValue, privacy: .public)")
        let decision = FocusDecision.Mode(rawValue: mode.rawValue) ?? .noChange
        // Engine down (cold launch by the Focus): store the mode; AppDelegate applies it once the engine is up.
        guard let engine = IntentBridge.engine else {
            UserDefaults.standard.set(decision.rawValue, forKey: Engine.focusFilterModeKey)
            return .result()
        }
        engine.applyFocus(decision)
        return .result()
    }
}
