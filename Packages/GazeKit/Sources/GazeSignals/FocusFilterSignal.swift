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

/// Decision 9 as a pure function: what a Focus Filter `perform()` does to the scheduler.
public struct FocusDecision: Equatable, Sendable {
    public enum Command: Equatable, Sendable { case stop, start }
    public var command: Command?
    public var stoppedByFocus: Bool

    /// `stops` is mode `stop`; no `pauses` and no `stops` means the Focus ended (mode `noChange`).
    public static func make(pauses: Bool, stops: Bool, stoppedByFocus: Bool) -> FocusDecision {
        if stops { return .init(command: .stop, stoppedByFocus: true) }
        if !pauses && stoppedByFocus { return .init(command: .start, stoppedByFocus: false) }
        return .init(command: nil, stoppedByFocus: stoppedByFocus)
    }
}
