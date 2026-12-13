import AppIntents
import GazeCore

struct TakeBreakIntent: AppIntent {
    static let title: LocalizedStringResource = "Take a Break"
    static let description = IntentDescription("Starts a break now.")
    static let openAppWhenRun = false

    @Parameter(title: "Minutes", description: "Leave empty for 5 minutes, or for a planned break that is about to start.", inclusiveRange: (1, 30))
    var minutes: Int?

    @MainActor func perform() async throws -> some IntentResult {
        let engine = try IntentBridge.requireEngine()
        if let minutes { engine.send(.customBreak(TimeInterval(min(max(minutes, 1), 30) * 60), .intent)) }
        else { engine.send(plainBreakCommand(.customBreak(300, .intent), plannedWarning: engine.scheduler.plannedWarning?.id)) }
        return .result()
    }
}

struct SnoozeIntent: AppIntent {
    static let title: LocalizedStringResource = "Snooze Break"
    static let description = IntentDescription("Postpones the next break.")
    static let openAppWhenRun = false

    @Parameter(title: "Minutes", default: 5, inclusiveRange: (1, 15))
    var minutes: Int

    @MainActor func perform() async throws -> some IntentResult {
        try IntentBridge.requireEngine().send(.snooze(TimeInterval(min(max(minutes, 1), 15) * 60)))
        return .result()
    }
}

struct SkipNextIntent: AppIntent {
    static let title: LocalizedStringResource = "Skip Next Break"
    static let openAppWhenRun = false

    @MainActor func perform() async throws -> some IntentResult {
        try IntentBridge.requireEngine().send(.skip)
        return .result()
    }
}

struct PauseIntent: AppIntent {
    static let title: LocalizedStringResource = "Pause Gaze"
    static let description = IntentDescription("Pauses reminders for some minutes, or until you resume.")
    static let openAppWhenRun = false

    @Parameter(title: "Minutes", description: "Leave empty to pause until resumed.")
    var minutes: Int?

    @MainActor func perform() async throws -> some IntentResult {
        let engine = try IntentBridge.requireEngine()
        if let minutes { engine.send(.pause(.minutes(min(max(minutes, 1), 1440)))) } else { engine.send(.pause(.indefinitely)) }
        return .result()
    }
}

struct ResumeIntent: AppIntent {
    static let title: LocalizedStringResource = "Resume Gaze"
    static let openAppWhenRun = false

    @MainActor func perform() async throws -> some IntentResult {
        try IntentBridge.requireEngine().send(.resume)
        return .result()
    }
}

struct StartIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Gaze"
    static let openAppWhenRun = false

    @MainActor func perform() async throws -> some IntentResult {
        try IntentBridge.requireEngine().send(.start)
        return .result()
    }
}

struct StopIntent: AppIntent {
    static let title: LocalizedStringResource = "Stop Gaze"
    static let openAppWhenRun = false

    @MainActor func perform() async throws -> some IntentResult {
        try IntentBridge.requireEngine().send(.stop)
        return .result()
    }
}

struct GetStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Gaze Status"
    static let description = IntentDescription("Says what Gaze is doing, when the next break is, and today's Screen Score.")
    static let openAppWhenRun = false

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let text = try IntentBridge.requireEngine().statusText()
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}
