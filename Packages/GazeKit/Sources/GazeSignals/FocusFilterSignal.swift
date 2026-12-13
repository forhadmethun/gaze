import GazeCore

/// Focus Filter "pause": a soft `.focus` reason while the Focus is on. The app target's `FocusMode` never reaches here, only this flag.
@MainActor public final class FocusFilterSignal: ActivitySignal {
    public static let shared = FocusFilterSignal()
    public var pauses = false

    public init() {}
    public func start() {}
    public func stop() {}
    public func contribute(to activity: inout Activity) {
        if pauses { activity.softReasons.insert(.focus) }
    }
}

/// Decision 9 as a pure function: what a Focus Filter `perform()`, or a launch with a stored Focus, does to Gaze.
public struct FocusDecision: Equatable, Sendable {
    public enum Mode: String, Sendable { case noChange, pause, stop }
    public enum Command: Equatable, Sendable { case stop, start }
    public var command: Command?
    public var stoppedByFocus: Bool
    public var pauses: Bool

    /// `noChange` means the Focus ended. The flag survives Focus A (stop) then Focus B (stop), and is never set for a Gaze that was already stopped.
    public static func make(mode: Mode, stoppedByFocus: Bool, isStopped: Bool) -> FocusDecision {
        switch mode {
        case .stop:
            let stop = !isStopped
            return .init(command: stop ? .stop : nil, stoppedByFocus: stoppedByFocus || stop, pauses: false)
        case .pause:
            return .init(command: nil, stoppedByFocus: stoppedByFocus, pauses: true)
        case .noChange:
            return .init(command: stoppedByFocus && isStopped ? .start : nil, stoppedByFocus: false, pauses: false)
        }
    }
}
