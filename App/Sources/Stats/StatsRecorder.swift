import Foundation
import GazeCore
import os

/// Feeds the `StatsStore`: events as they happen, time totals each tick. Nothing is written while stats are off.
@MainActor final class StatsRecorder {
    private static let log = Logger(category: "stats")
    private static let flushInterval: TimeInterval = 60
    private let store: StatsStore
    private let calendar = Calendar.autoupdatingCurrent
    var settings = StatsSettings()
    /// The session in progress; the Engine sets it each tick.
    var ongoing: Session?
    private var sinceFlush: TimeInterval = 0
    private var lastDay: String

    init(store: StatsStore, settings: StatsSettings = StatsSettings()) {
        self.store = store
        self.settings = settings
        lastDay = dayKey(Date(), calendar: calendar)
        prune()
    }

    var today: DayStats { store.day(dayKey(Date(), calendar: calendar)) }
    var todayScore: Int? { screenScore(today, ongoing: ongoing.flatMap { $0.duration > 0 ? $0 : nil }) }

    /// Events are rare, so the rollups go to disk at once.
    func record(_ event: StatsEvent, at: Date = Date()) {
        guard settings.enabled else { return }
        store.record(event, at: at)
        flush()
    }

    /// `delta` is the tick's length (0 after a sleep or stall: the away accounting owns that gap).
    func tick(delta: TimeInterval, state: SchedulerState, away: Bool, frontmostApp: String?, site: (browser: String, domain: String)?, wall: Date) {
        guard settings.enabled else { return }
        let day = dayKey(wall, calendar: calendar)
        if day != lastDay { flush(); lastDay = day; prune() }
        guard delta > 0 else { return }
        var onBreak = false
        if case .onBreak = state { onBreak = true }
        let screen = away || onBreak ? 0 : delta
        var active = 0.0
        switch state {
        case .working, .warning, .countdown, .deferred: active = away ? 0 : delta // where the scheduler counts work
        default: break
        }
        // A tick that crosses local midnight is split, so each day gets its own share.
        let midnight = calendar.startOfDay(for: wall), before = wall.timeIntervalSince(midnight)
        if delta > before, before >= 0 {
            let f = before / delta
            add(screen * (1 - f), active * (1 - f), app: frontmostApp, site: site, at: midnight.addingTimeInterval(-0.001))
            add(screen * f, active * f, app: frontmostApp, site: site, at: wall)
        } else {
            add(screen, active, app: frontmostApp, site: site, at: wall)
        }
        sinceFlush += delta
        if sinceFlush >= Self.flushInterval { flush() }
    }

    private func add(_ screen: TimeInterval, _ active: TimeInterval, app: String?, site: (browser: String, domain: String)?, at: Date) {
        guard screen > 0 || active > 0 else { return }
        store.addTime(screen: screen, active: active, app: settings.appUsage && screen > 0 ? app : nil, site: screen > 0 ? site : nil, at: at)
    }

    func flush() {
        guard settings.enabled else { return }
        do { try store.flush(); sinceFlush = 0 } catch { Self.log.error("stats flush failed: \(error, privacy: .public)") }
    }

    private func prune() {
        if settings.enabled { store.prune(now: Date(), retentionDays: settings.retentionDays) }
    }
}
