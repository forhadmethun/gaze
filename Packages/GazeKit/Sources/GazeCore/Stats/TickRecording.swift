import Foundation

/// One tick's time totals (Decision 6). `delta` is the tick's length, 0 across a sleep or stall (`reminderDelta`).
/// Screen time: present and not on a break. Active work: present in the states where the scheduler counts work.
/// A tick that crosses local midnight is split by time. `ownBundleID` is never attributed to an app.
public func recordTick(store: StatsStore, calendar: Calendar, settings: StatsSettings, delta: TimeInterval, state: SchedulerState, away: Bool,
                       app: String?, site: (browser: String, domain: String)?, ownBundleID: String?, wall: Date) {
    guard settings.enabled, delta > 0, !away else { return }
    var screen = delta, active = 0.0
    switch state {
    case .onBreak: screen = 0
    case .working, .warning, .countdown, .deferred: active = delta
    default: break
    }
    guard screen > 0 else { return }
    let app = settings.appUsage && app != ownBundleID ? app : nil
    let midnight = calendar.startOfDay(for: wall), before = wall.timeIntervalSince(midnight)
    if delta > before {
        let f = before / delta
        store.addTime(screen: screen * (1 - f), active: active * (1 - f), app: app, site: site, at: midnight.addingTimeInterval(-0.001))
        store.addTime(screen: screen * f, active: active * f, app: app, site: site, at: wall)
    } else {
        store.addTime(screen: screen, active: active, app: app, site: site, at: wall)
    }
}
