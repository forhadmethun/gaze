import Foundation
import GazeCore
import Testing

struct TickRecordingTests {
    private let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    private func at(_ d: Int, _ h: Int, _ m: Int, _ s: Int) -> Date { cal.date(from: DateComponents(timeZone: cal.timeZone, year: 2026, month: 3, day: d, hour: h, minute: m, second: s))! }
    private func makeStore() -> (StatsStore, URL) {
        let dir = FileManager.default.temporaryDirectory.appending(path: "gaze-tick-\(UUID().uuidString)")
        return (StatsStore(directory: dir, calendar: cal), dir)
    }
    private func tick(_ store: StatsStore, _ s: StatsSettings = StatsSettings(), delta: TimeInterval, state: SchedulerState = .working, away: Bool = false,
                      app: String? = "com.app", wall: Date) {
        recordTick(store: store, calendar: cal, settings: s, delta: delta, state: state, away: away, app: app, site: nil, ownBundleID: "dev.gaze", wall: wall)
    }

    @Test func tickCrossingMidnightSplitsByTime() {
        let (store, _) = makeStore()
        tick(store, delta: 4, wall: at(2, 0, 0, 1)) // 3 s on day 1, 1 s on day 2
        #expect(abs(store.day("2026-03-01").screenTime - 3) < 0.01)
        #expect(abs(store.day("2026-03-02").screenTime - 1) < 0.01)
        #expect(abs(store.day("2026-03-01").activeWork - 3) < 0.01)
        #expect(abs(store.day("2026-03-02").apps["com.app"]! - 1) < 0.01)
    }

    @Test func disabledLeavesNoFilesAndResumesWithoutCatchUp() throws {
        let (store, dir) = makeStore()
        var s = StatsSettings(); s.enabled = false
        tick(store, s, delta: 1, wall: at(1, 12, 0, 0))
        #expect(!FileManager.default.fileExists(atPath: dir.path))
        #expect(store.day("2026-03-01") == DayStats())
        s.enabled = true
        tick(store, s, delta: 1, wall: at(1, 12, 0, 1))
        #expect(store.day("2026-03-01").screenTime == 1)
    }

    @Test func appUsageOffKeepsScreenTimeButNoApps() {
        let (store, _) = makeStore()
        var s = StatsSettings(); s.appUsage = false
        tick(store, s, delta: 1, wall: at(1, 12, 0, 0))
        #expect(store.day("2026-03-01").screenTime == 1 && store.day("2026-03-01").apps.isEmpty)
    }

    @Test func sleepGapAddsNothing() {
        let (store, _) = makeStore()
        tick(store, delta: reminderDelta(gap: 3600), wall: at(1, 12, 0, 0))
        #expect(store.day("2026-03-01") == DayStats())
    }

    @Test func ownBundleIdNeverInAppsButScreenTimeCounts() {
        let (store, _) = makeStore()
        tick(store, delta: 1, app: "dev.gaze", wall: at(1, 12, 0, 0))
        #expect(store.day("2026-03-01").apps.isEmpty && store.day("2026-03-01").screenTime == 1)
    }

    @Test func awayAndBreakEarnNoScreenTime() {
        let (store, _) = makeStore()
        tick(store, delta: 1, away: true, wall: at(1, 12, 0, 0))
        tick(store, delta: 1, state: .stopped, wall: at(1, 12, 0, 1))
        let d = store.day("2026-03-01")
        #expect(d.screenTime == 1 && d.activeWork == 0)
    }
}
