import Foundation
import Testing
@testable import GazeCore

private func settings(_ lock: LockOnBreak, long: Bool = false) -> GazeSettings {
    var s = GazeSettings.preset(.balanced); s.lockOnBreak = lock; s.longEvery = 1
    if long { s.longBreak = 120 }
    return s
}

private func locks(_ fx: [Effect]) -> Int { fx.filter { $0 == .lockScreen }.count }

private func lockFollowsStart(_ fx: [Effect]) -> Bool {
    guard let i = fx.firstIndex(where: { if case .startBreak = $0 { true } else { false } }) else { return false }
    return fx.index(after: i) < fx.endIndex && fx[fx.index(after: i)] == .lockScreen
}

@Suite struct LockOnBreakTests {
    @Test func lockOnlyForScheduledOrUIShortAndLong() {
        var h = Harness(settings: settings(.all))
        let scheduled = h.advance(1200)
        #expect(locks(scheduled) == 1 && lockFollowsStart(scheduled))
        h.advance(20)
        let ui = h.send(.startBreakNow)
        #expect(locks(ui) == 1 && lockFollowsStart(ui))
        h.advance(20)
        #expect(locks(h.send(.startNextBreak(.ui))) == 1)
        h.advance(20)
        for source in [BreakSource.url, .intent, .demo] { // never lock
            #expect(locks(h.send(.startNextBreak(source))) == 0)
            h.send(.emergencyExit)
        }
        #expect(locks(h.send(.customBreak(120, .ui))) == 0)
        h.send(.emergencyExit)
        #expect(locks(h.send(.customBreak(120, .url))) == 0)
    }

    @Test func plannedBreakNeverLocks() {
        var s = settings(.all); s.workInterval = 7200
        s.plannedBreaks = [PlannedBreak(name: "Lunch", symbol: "fork.knife", start: DateComponents(hour: 10, minute: 30), duration: 600, days: Set(1...7))]
        var h = Harness(settings: s)
        let fx = h.advance(1900)
        #expect(fx.contains { if case .startBreak(let b) = $0 { b.kind == .planned } else { false } })
        #expect(locks(fx) == 0)
    }

    @Test func longOnlyLocksOnlyLongBreaks() {
        var h = Harness(settings: settings(.longOnly, long: true))
        // longEvery 1: the first break is short, the second is long.
        #expect(locks(h.advance(1200)) == 0)
        h.advance(20)
        let long = h.advance(1200)
        #expect(long.contains { if case .startBreak(let b) = $0 { b.kind == .long } else { false } })
        #expect(locks(long) == 1)
    }

    @Test func scheduledLongBreakLocksWithAll() {
        var h = Harness(settings: settings(.all, long: true))
        h.advance(1200); h.advance(20) // the short break
        let long = h.advance(1200)
        #expect(long.contains { if case .startBreak(let b) = $0 { b.kind == .long } else { false } })
        #expect(locks(long) == 1)
    }

    @Test func holdOffExpiryNeverLocks() {
        // The cap ran out while the user was still typing: the break starts, the Mac stays unlocked.
        var h = Harness(settings: settings(.all)); h.advance(1199)
        let typing = Activity(holdOff: true)
        #expect(h.advance(1, typing).contains(.showHoldOff))
        let started = h.advance(60, typing)
        #expect(started.contains { if case .startBreak = $0 { true } else { false } })
        #expect(locks(started) == 0)
    }

    @Test func offNeverLocks() {
        var h = Harness(settings: settings(.off, long: true))
        #expect(locks(h.advance(1200 + 20 + 1200 + 120)) == 0)
        #expect(locks(h.send(.startBreakNow)) == 0)
    }

    @Test func noLockOnRestore() {
        let info = BreakInfo(kind: .short, total: 20, remaining: 8, skip: .anytime, endEarlyAt: 16, snoozable: true)
        let snap = SchedulerSnapshot(stateTag: "onBreak", activeWork: 0, dueAtWork: 1200, cycleCount: 0, snoozesUsed: 0,
                                     breakInfo: info, breakElapsed: 12, pausedUntil: nil, savedAt: date("2026-12-14 09:59:50"))
        for launch in [LaunchDecision.restore(snap), .abandonBreak(snap, .taken)] {
            var sch = Scheduler(settings: settings(.all), calendar: berlin, now: TickInput(mono: 1000, wall: date("2026-12-14 10:00:00")), launch: launch)
            #expect(locks(sch.launchEffects) == 0)
            #expect(locks(sch.tick(TickInput(mono: 1001, wall: date("2026-12-14 10:00:01"), activity: Activity()))) == 0)
        }
    }

    @Test func unknownLockOnBreakFallsBack() throws {
        let s = try JSONDecoder().decode(GazeSettings.self, from: Data(#"{"lockOnBreak":"always","workInterval":1500}"#.utf8))
        #expect(s.lockOnBreak == .off && s.workInterval == 1500)
        let ok = try JSONDecoder().decode(GazeSettings.self, from: Data(#"{"lockOnBreak":"longOnly"}"#.utf8))
        #expect(ok.lockOnBreak == .longOnly)
    }
}
