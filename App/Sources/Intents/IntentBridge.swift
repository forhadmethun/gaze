import AppIntents

/// Intents are created by the system, so they reach the engine through this.
@MainActor
enum IntentBridge {
    static weak var engine: Engine?

    /// The running engine, or the error Shortcuts shows when the app isn't up.
    static func requireEngine() throws -> Engine {
        guard let engine else { throw GazeNotRunning() }
        return engine
    }
}

struct GazeNotRunning: LocalizedError {
    var errorDescription: String? { String(localized: "Gaze is not running.") }
}
