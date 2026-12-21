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

    /// Today and every kept day before it, oldest first, so the Stats screen can page back through the history.
    var recentDays: [(key: String, stats: DayStats)] { store.days(endingAt: Date(), count: settings.retentionDays + 1) }

    /// Clears the in-memory rollups with the files, so the next flush writes nothing old back.
    func deleteAll() {
        store.deleteAll()
        sinceFlush = 0
    }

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
        recordTick(store: store, calendar: calendar, settings: settings, delta: delta, state: state, away: away, app: frontmostApp, site: site,
                   ownBundleID: Bundle.main.bundleIdentifier, wall: wall)
        sinceFlush += delta
        if sinceFlush >= Self.flushInterval { flush() }
    }

    func flush() {
        guard settings.enabled else { return }
        do { try store.flush(); sinceFlush = 0 } catch { Self.log.error("stats flush failed: \(error, privacy: .public)") }
    }

    private func prune() {
        if settings.enabled { store.prune(now: Date(), retentionDays: settings.retentionDays) }
    }
}
