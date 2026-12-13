import CoreGraphics
import Foundation
import GazeCore

/// Seconds since the last HID input of any kind.
public final class IdleSignal: ActivitySignal {
    public init() {}
    @MainActor public func start() {}
    @MainActor public func stop() {}
    @MainActor public func contribute(to activity: inout Activity) { activity.idleSeconds = Self.seconds() }

    // ~0 is kCGAnyInputEventType.
    public static func seconds() -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)
    }
}
