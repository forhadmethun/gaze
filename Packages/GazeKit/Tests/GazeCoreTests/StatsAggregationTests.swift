import Foundation
import Testing
@testable import GazeCore

private func day(work: TimeInterval = 0, screen: TimeInterval = 0, sessions: [TimeInterval] = []) -> DayStats {
    var d = DayStats(); d.activeWork = work; d.screenTime = screen
    d.sessions = sessions.map { Session(duration: $0, target: 1200) }
    return d
}

struct StatsAggregationTests {
    // 2026-12-13 is a Sunday: the week is Mon 07 ... Sun 13.
    @Test func weekIsMondayFirstAndPadsMissingDays() {
        let days = ["2026-12-09", "2026-12-10", "2026-12-11", "2026-12-12", "2026-12-13"].map { (key: $0, stats: day(work: 60)) }
        let week = weekRollup(days, calendar: berlin)
        #expect(week.map(\.key) == ["2026-12-07", "2026-12-08", "2026-12-09", "2026-12-10", "2026-12-11", "2026-12-12", "2026-12-13"])
        #expect(week[0].stats == DayStats() && week[2].stats.activeWork == 60)
    }

    @Test func weekDropsPreviousWeekAndPadsForwardOnMonday() {
        let days = ["2026-12-13", "2026-12-14"].map { (key: $0, stats: day(work: 5)) }
        let week = weekRollup(days, calendar: berlin)
        #expect(week.first?.key == "2026-12-14" && week.last?.key == "2026-12-20")
        #expect(week.count == 7 && week[0].stats.activeWork == 5 && week[1].stats == DayStats())
    }

    @Test func weeksBackPicksTheEarlierWeekWhole() {
        // Newest day Wed 16 Dec; one week back is Mon 07 ... Sun 13, including days after Wed 09.
        let days = ["2026-12-07", "2026-12-12", "2026-12-16"].map { (key: $0, stats: day(work: 60)) }
        let week = weekRollup(days, calendar: berlin, weeksBack: 1)
        #expect(week.first?.key == "2026-12-07" && week.last?.key == "2026-12-13")
        #expect(week[0].stats.activeWork == 60 && week[5].stats.activeWork == 60 && week[6].stats == DayStats())
    }

    @Test func medianAndLongest() {
        #expect(sessionSummary([]).median == nil && sessionSummary([]).longest == nil)
        let odd = sessionSummary([day(sessions: [600, 3000, 1200])], ongoing: nil)
        #expect(odd.median == 1200 && odd.longest == 3000)
        let even = sessionSummary([day(sessions: [600, 1000]), day(sessions: [2000, 4000])], ongoing: nil)
        #expect(even.median == 1500 && even.longest == 4000)
        let ongoing = sessionSummary([day(sessions: [600])], ongoing: Session(duration: 900, target: 1200))
        #expect(ongoing.median == 750 && ongoing.longest == 900)
    }

    @Test func topUsageSplitsBrowsersAndKeepsLeftover() {
        var a = DayStats()
        a.apps = ["com.xcode": 500, "com.browser": 400, "com.notes": 50]
        a.sites = ["com.browser": ["a.com": 250, "b.org": 100]]
        var b = DayStats()
        b.sites = ["com.other": ["a.com": 50]]; b.apps = ["com.other": 50]
        let rows = topUsage([a, b], limit: 10)
        let got = rows.map { "\($0.id):\(Int($0.seconds)):\($0.isSite)" }
        #expect(got == ["com.xcode:500:false", "a.com:300:true", "b.org:100:true", "com.browser:50:false", "com.notes:50:false"])
        #expect(rows.count == 5) // com.other has no leftover
    }

    @Test func topUsageCapsAtTenAndClampsNegativeLeftover() {
        var d = DayStats()
        for i in 0..<15 { d.apps["app\(i)"] = Double(100 + i) }
        d.apps["br"] = 10; d.sites = ["br": ["x.com": 20]] // sites exceed browser time: no negative leftover
        let rows = topUsage([d], limit: 10)
        #expect(rows.count == 10 && rows[0].id == "app14")
        #expect(!rows.contains { $0.id == "br" })
    }

    @Test func deleteAllClearsMemoryAndDisk() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "gaze-stats-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let s = StatsStore(directory: dir, calendar: berlin)
        let t = date("2026-12-14 10:00:00")
        s.record(.snoozed, at: t); s.addTime(screen: 60, active: 60, app: "a", site: nil, at: t)
        try s.flush()
        s.deleteAll()
        #expect(s.day("2026-12-14") == DayStats())
        try s.flush() // the next flush must not resurrect anything
        #expect(StatsStore(directory: dir, calendar: berlin).day("2026-12-14") == DayStats())
        #expect(((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".jsonl") }.isEmpty)
    }
}

struct BreakTimeTests {
    @Test func breakTimeSumsEndedAndNaturalBreaksAndUndoSubtracts() {
        var d = DayStats()
        d.apply(.breakEnded(.short, .taken, 20)); d.apply(.breakEnded(.custom, .skipped, 5)); d.apply(.breakEnded(.planned, .taken, 100))
        d.apply(.naturalBreak(.short, 300))
        #expect(d.breakTime == 425)
        d.apply(.naturalBreakUndone(removesSession: false, duration: 300)); #expect(d.breakTime == 125)
        d.apply(.naturalBreakUndone(removesSession: false, duration: 999)); #expect(d.breakTime == 0) // floor
    }

    @Test func oldRollupsAndLogLinesStillDecode() throws {
        let d = try JSONDecoder().decode(DayStats.self, from: Data(#"{"screenTime":5}"#.utf8))
        #expect(d.breakTime == 0 && d.screenTime == 5)
        let e = try JSONDecoder().decode(StatsEvent.self, from: Data(#"{"naturalBreakUndone":{"removesSession":true}}"#.utf8))
        #expect(e == .naturalBreakUndone(removesSession: true, duration: nil))
        var x = DayStats(); x.apply(e); #expect(x.breakTime == 0)
    }
}
