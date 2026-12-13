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
        UserDefaults.standard.set(mode.rawValue, forKey: Engine.focusFilterModeKey)
        FocusFilterSignal.shared.pauses = mode == .pause
        // With the engine down there's nothing to stop or start; the persisted flags carry over to the next launch.
        guard let engine = IntentBridge.engine else { return .result() }
        let d = FocusDecision.make(pauses: mode == .pause, stops: mode == .stop, stoppedByFocus: engine.stoppedByFocus)
        // A Gaze the user had already stopped isn't ours to restart when the Focus ends.
        engine.stoppedByFocus = d.stoppedByFocus && !(d.command == .stop && engine.scheduler.state == .stopped)
        switch d.command {
        case .stop: engine.send(.stop)
        case .start: engine.send(.start)
        case nil: break
        }
        return .result()
    }
}
