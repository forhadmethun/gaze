import Foundation

/// Monotonic seconds from one fixed origin, shared by Engine ticks and signal event stamps.
/// ContinuousClock keeps counting through sleep, which away accounting needs.
public enum MonoClock {
    private static let origin = ContinuousClock.now

    public static func now() -> TimeInterval {
        let base = origin // read first so the origin is set before `now` is sampled (never negative)
        let d = ContinuousClock.now - base
        return TimeInterval(d.components.seconds) + TimeInterval(d.components.attoseconds) * 1e-18
    }
}
