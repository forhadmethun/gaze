import GazeCore

/// Manual "I'm presenting" (hard reason). Toggled by the menu, `presenting?on=` and the Debug menu. Not persisted (v1).
@MainActor public final class PresentingSignal: ActivitySignal {
    public var isOn = false
    public init() {}
    public func start() {}
    public func stop() {}
    public func contribute(to activity: inout Activity) {
        if isOn { activity.hardReasons.insert(.presenting) }
    }
}
