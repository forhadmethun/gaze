import GazeCore

/// One macOS detector. The hub asks every signal to add what it sees to the tick's `Activity`.
public protocol ActivitySignal: AnyObject {
    @MainActor func start()
    @MainActor func stop()
    @MainActor func contribute(to activity: inout Activity)
}
