import AppIntents
import os

enum FocusMode: String, AppEnum {
    case noChange, pause, stop

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Gaze Mode")
    static let caseDisplayRepresentations: [FocusMode: DisplayRepresentation] = [
        .noChange: "No change", .pause: "Pause breaks", .stop: "Stop Gaze",
    ]
}

struct GazeFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Set Gaze Mode"
    static let description: IntentDescription? = "Pause or stop Gaze while this Focus is on."

    @Parameter(title: "Mode", default: .noChange)
    var mode: FocusMode

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(mode.rawValue)") }

    func perform() async throws -> some IntentResult {
        Logger(category: "intents").info("focus filter mode=\(mode.rawValue, privacy: .public)")
        return .result()
    }
}
