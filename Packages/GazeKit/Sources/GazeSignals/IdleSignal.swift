import CoreGraphics
import GazeCore

/// Seconds since the last HID input of any kind.
public final class IdleSignal: ActivitySignal {
    public init() {}
    @MainActor public func start() {}
    @MainActor public func stop() {}
    @MainActor public func contribute(to activity: inout Activity) {
        // ~0 is kCGAnyInputEventType.
        activity.idleSeconds = CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)
    }
}
