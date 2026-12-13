import Foundation
import Testing
@testable import GazeCore

private func sessions(_ fx: [Effect]) -> [Effect] {
    fx.filter { if case .record(.sessionEnded) = $0 { true } else { false } }
}

struct SchedulerSessionTests {
    @Test func skipDoesNotEndSession() {
        var h = Harness(settings: .preset(.balanced))
        var fx = h.advance(1200)
        fx += h.advance(5); fx += h.send(.skip)
        fx += h.advance(300); fx += h.send(.startBreakNow); fx += h.advance(21)
        #expect(sessions(fx) == [.record(.sessionEnded(duration: 1500, target: 1200))])
    }

    @Test func naturalBreakEndsSession() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        h.advance(1, Activity(events: [.init(kind: .lock, mono: h.mono)])); h.advance(299)
        let fx = h.advance(1, Activity(events: [.init(kind: .unlock, mono: h.mono)]))
        #expect(sessions(fx) == [.record(.sessionEnded(duration: 600, target: 1200))])
    }

    @Test func targetIsIntervalAtSessionStart() {
        var h = Harness(settings: .preset(.balanced)); h.advance(300)
        var s = GazeSettings.preset(.balanced); s.workInterval = 2400
        h.scheduler.apply(settings: s, at: h.input)
        var fx = h.advance(1200)
        // due is now 2400 of work; run to the break and through it
        fx += h.advance(900); fx += h.advance(21)
        fx += h.advance(2400); fx += h.advance(21)
        let e = sessions(fx)
        #expect(e.count == 2)
        #expect(e.first == .record(.sessionEnded(duration: 2400, target: 1200)))
        #expect(e.last == .record(.sessionEnded(duration: 2400, target: 2400)))
    }

    @Test func snoozeRecordsSnoozed() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1150)
        #expect(h.send(.snooze(300)).contains(.record(.snoozed)))
    }

    @Test func snapshotKeepsSession() {
        var h = Harness(settings: .preset(.balanced)); h.advance(500)
        let snap = h.scheduler.snapshot(wall: h.clock.wall)
        #expect(snap.sessionWork == 500 && snap.sessionTarget == 1200)
        let old = try! JSONDecoder().decode(SchedulerSnapshot.self, from: JSONEncoder().encode(snap))
        #expect(old == snap)
    }

    @Test func plannedAutoCompleteAndLaterNaturalBreakEndOneSession() {
        var s = GazeSettings.preset(.balanced)
        s.plannedBreaks = [PlannedBreak(name: "Lunch", symbol: "fork.knife", start: DateComponents(hour: 10, minute: 30), duration: 600, days: Set(1...7))]
        var h = Harness(settings: s); h.advance(1499)
        var fx = h.advance(1, Activity(events: [.init(kind: .willSleep, mono: h.mono)])) // 10:25:00
        fx += h.jump(41 * 60 - 1500, idle: 0, events: [.didWake]) // wake 10:41:00, the whole window slept through
        #expect(sessions(fx).count == 1) // the post-window natural break finds the session already ended
        #expect(fx.contains(.record(.naturalBreak(.short, 60))))
    }

    @Test func plannedTakenEndsSession() {
        var s = GazeSettings.preset(.balanced)
        s.plannedBreaks = [PlannedBreak(name: "Lunch", symbol: "fork.knife", start: DateComponents(hour: 10, minute: 30), duration: 600, days: Set(1...7))]
        var h = Harness(settings: s)
        let fx = h.advance(1800 + 601)
        #expect(sessions(fx) == [.record(.sessionEnded(duration: 1800, target: 1200))]) // the regular break waited for it (§6.6)
    }
}
