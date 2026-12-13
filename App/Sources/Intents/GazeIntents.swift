import AppIntents

struct GetStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Gaze Status"

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard let engine = IntentBridge.engine else { return .result(value: "unavailable") }
        return .result(value: String(describing: engine.scheduler.state))
    }
}
