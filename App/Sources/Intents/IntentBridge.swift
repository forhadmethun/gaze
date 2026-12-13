/// Intents are created by the system, so they reach the engine through this.
@MainActor
enum IntentBridge {
    static weak var engine: Engine?
}
