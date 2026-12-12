import Foundation
import Testing
@testable import GazeCore

private func startedBreak(_ effects: [Effect]) -> BreakInfo? {
    for e in effects { if case .startBreak(let b) = e { return b } }
    return nil
}

private func isOnBreak(_ state: SchedulerState) -> Bool {
    if case .onBreak = state { true } else { false }
}

struct SchedulerCoreTests {
    @Test func warningAt60sCountdownAt5sBreakAtDue() {
        var h = Harness(settings: .preset(.balanced))
        #expect(!h.advance(1139).contains { if case .showToast = $0 { true } else { false } })
        let warn = h.advance(1)
        #expect(warn.contains(.showToast(.short, secondsLeft: 60)))
        #expect(warn.contains(.playSound(.headsUp)))
        #expect(h.scheduler.state == .warning(secondsLeft: 60))
        #expect(h.advance(55).contains(.showCountdown(5, .short)))
        #expect(h.scheduler.state == .countdown(5))
        let e = h.advance(5)
        #expect(e.contains(.startBreak(BreakInfo(kind: .short, total: 20, remaining: 20, skip: .after(5), endEarlyAt: 16, snoozable: true))))
        #expect(e.contains(.playSound(.breakStart)))
        #expect(e.contains(.persist))
    }

    @Test func breakEndsTakenAndWorkResets() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1200)
        let e = h.advance(20)
        #expect(e.contains(.endBreak(.taken)))
        #expect(e.contains(.record(.breakEnded(.short, .taken, 20))))
        #expect(e.contains(.playSound(.breakEnd)))
        #expect(h.scheduler.state == .working); #expect(h.scheduler.secondsUntilDue == 1200)
    }

    @Test func longBreakEveryThirdIncludingSkips() {
        var h = Harness(settings: .preset(.deepFocus))
        h.advance(2700); h.advance(30)           // short 1 taken
        h.advance(2700); h.advance(5); h.send(.skip) // short 2 skipped (Balanced: wait 5 s first)
        h.advance(2700); h.advance(30)           // short 3
        #expect(h.scheduler.nextBreakKind == .long)
        #expect(h.advance(2700).contains { if case .startBreak(let b) = $0 { b.kind == .long && b.total == 300 } else { false } })
        h.advance(300)
        #expect(h.scheduler.nextBreakKind == .short)
    }

    @Test func snoozeLimitAndRestartedWarning() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1140)
        let s = h.send(.snooze(300)); #expect(h.scheduler.secondsUntilDue == 360)
        #expect(s.contains(.hideToast)); #expect(h.scheduler.state == .working)
        #expect(h.advance(300).contains(.showToast(.short, secondsLeft: 60)))
        h.send(.snooze(60)); h.advance(1); h.send(.snooze(60)); #expect(h.scheduler.snoozesRemaining == 0)
        let before = h.scheduler.secondsUntilDue; h.send(.snooze(60)); #expect(h.scheduler.secondsUntilDue == before)
    }

    @Test func snoozeOnlyDuringWarningRejectsEarlySnooze() {
        var s = GazeSettings.preset(.balanced); s.snoozeOnlyDuringWarning = true
        var h = Harness(settings: s); h.advance(100)
        h.send(.snooze(300)); #expect(h.scheduler.secondsUntilDue == 1100)
        h.advance(1040)
        h.send(.snooze(300)); #expect(h.scheduler.secondsUntilDue == 360)
    }

    @Test func hardcoreHasNoSkipNoEndEarlyNoSnooze() {
        var s = GazeSettings.preset(.balanced); s.difficulty = .hardcore
        var h = Harness(settings: s)
        h.advance(1140)
        h.send(.snooze(300)); #expect(h.scheduler.secondsUntilDue == 60)
        let b = startedBreak(h.advance(60))
        #expect(b == BreakInfo(kind: .short, total: 20, remaining: 20, skip: .none, endEarlyAt: nil, snoozable: false))
        h.advance(18)
        #expect(h.send(.skip).isEmpty); #expect(h.send(.endEarly).isEmpty); #expect(h.send(.snooze(60)).isEmpty)
        #expect(isOnBreak(h.scheduler.state))
    }

    @Test func customBreakAlwaysSkippableAndCapped() {
        var h = Harness(settings: { var s = GazeSettings.preset(.balanced); s.difficulty = .hardcore; return s }())
        let e = h.send(.customBreak(7200, .url))
        #expect(e.contains { if case .startBreak(let b) = $0 { b.total == 1800 && b.skip == .after(5) } else { false } })
        var h2 = Harness(settings: .preset(.balanced)); let e2 = h2.send(.customBreak(10, .ui))
        #expect(e2.contains { if case .startBreak(let b) = $0 { b.total == 60 } else { false } })
        var h3 = Harness(settings: { var s = GazeSettings.preset(.balanced); s.difficulty = .casual; return s }())
        #expect(startedBreak(h3.send(.customBreak(1, .demo))) == BreakInfo(kind: .custom, total: 5, remaining: 5, skip: .anytime, endEarlyAt: 4, snoozable: true))
    }

    @Test func endEarlyOnlyAfter80Percent() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1200 + 15)
        #expect(h.send(.endEarly).isEmpty); #expect(isOnBreak(h.scheduler.state))
        h.advance(1)
        #expect(h.send(.endEarly).contains(.endBreak(.endedEarly)))
        #expect(h.scheduler.state == .working); #expect(h.scheduler.secondsUntilDue == 1200)
    }

    @Test func emergencyExitCountsSkippedAndAdvancesCycle() {
        var s = GazeSettings.preset(.deepFocus); s.difficulty = .hardcore
        var h = Harness(settings: s)
        for _ in 0..<3 {
            h.advance(2700)
            let e = h.send(.emergencyExit)
            #expect(e.contains(.endBreak(.emergency)))
            #expect(e.contains(.record(.breakEnded(.short, .emergency, 0))))
            #expect(h.scheduler.state == .working)
        }
        #expect(h.scheduler.nextBreakKind == .long)
    }

    @Test func secondsUntilDueNeverNegativeUnderRepeatedPauseResume() {   // Review Focus 5
        var h = Harness(settings: .preset(.balanced)); h.advance(1195)
        for _ in 0..<10 { h.send(.pause(.minutes(15))); h.advance(2); h.send(.resume); #expect(h.scheduler.secondsUntilDue >= 15) }
        #expect(h.scheduler.state == .warning(secondsLeft: 15))
    }

    @Test func timedPauseResumesOnItsOwn() {
        var h = Harness(settings: .preset(.balanced)); h.advance(100)
        h.send(.pause(.minutes(15)))
        #expect(h.scheduler.state == .paused(until: date("2026-12-14 10:16:40")))
        h.advance(900)
        #expect(h.scheduler.state == .working); #expect(h.scheduler.secondsUntilDue == 1100)
    }
}
