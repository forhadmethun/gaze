import CoreGraphics
import Foundation
import GazeCore

/// Rule 5: the user is mid-input if a key, drag or scroll happened in the last 2 s. Needs no permission.
public final class HoldOffSignal: ActivitySignal {
    public static let threshold: TimeInterval = 2
    private static let types: [CGEventType] = [.keyDown, .leftMouseDragged, .scrollWheel]

    public init() {}
    @MainActor public func start() {}
    @MainActor public func stop() {}
    @MainActor public func contribute(to activity: inout Activity) {
        activity.holdOff = Self.types.contains { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) < Self.threshold }
    }
}
