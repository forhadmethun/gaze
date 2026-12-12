import GazeCore

/// Merges every signal into one `Activity` per tick.
@MainActor public final class SignalHub {
    private let signals: [any ActivitySignal]

    public init(signals: [any ActivitySignal]) {
        self.signals = signals
        signals.forEach { $0.start() }
    }

    public func snapshot() -> Activity {
        var activity = Activity()
        for signal in signals { signal.contribute(to: &activity) }
        return activity
    }

    public func stopAll() { signals.forEach { $0.stop() } }
}
