import Foundation

/// Menu-bar text (spec §9, §10 CPU: seconds only under 10 min). Derived from monotonic seconds only.
public enum MenuBarFormatter {
    /// Nil means icon only.
    public static func title(state: SchedulerState, secondsUntilDue: TimeInterval, secondsSinceBreak: TimeInterval, nextKind: BreakKind,
                             mode: MenuBarMode, style: MenuBarStyle, now: Date = .now) -> String? {
        guard style != .icon else { return nil }
        switch state {
        case .safeMode:
            return "Safe mode" // must be visible: breaks are off after a crash
        case .stopped, .outsideOfficeHours:
            return nil
        case .deferred(let reasons):
            // Sets have no order: hard reasons first, then by label, so the title doesn't flip between ticks.
            return reasons.sorted { ($0.isHard ? 0 : 1, $0.label) < ($1.isHard ? 0 : 1, $1.label) }.first?.label
        case .paused(let until):
            guard let until else { return "Paused" }
            let left = seconds(until.timeIntervalSince(now))
            return "Paused " + (left >= 3600 ? hoursMinutes(left) : "\((left + 59) / 60)m")
        case .onBreak(let info):
            return clock(seconds(info.remaining))
        case .working, .warning, .countdown, .holdingOff:
            if mode == .sinceLastBreak { return "\(Int(max(0, secondsSinceBreak)) / 60)m" }
            let n = seconds(secondsUntilDue)
            let text = n < 600 ? clock(n) : n < 3600 ? "\(n / 60)m" : hoursMinutes(n)
            return nextKind == .long ? "Long " + text : text
        }
    }

    /// Elapsed fraction of the interval, 0…1, for the ring icon.
    public static func progress(secondsUntilDue: TimeInterval, interval: TimeInterval) -> Double {
        guard interval > 0 else { return 1 }
        return min(1, max(0, 1 - secondsUntilDue / interval))
    }

    /// Whole seconds, rounded up like the scheduler's countdown, never negative.
    private static func seconds(_ t: TimeInterval) -> Int { Int(max(0, t).rounded(.up)) }
    private static func clock(_ n: Int) -> String { String(format: "%d:%02d", n / 60, n % 60) }
    private static func hoursMinutes(_ n: Int) -> String { String(format: "%dh %02dm", n / 3600, n % 3600 / 60) }
}
