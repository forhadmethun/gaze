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

    @Test func skipAheadLimitPerDaySurvivesRelaunchAndResetsTomorrow() {
        var settings = GazeSettings(); settings.skipAheadLimit = 2
        var h = Harness(settings: settings)
        h.advance(1)
        #expect(h.scheduler.skipsAheadRemaining == 2)
        #expect(h.send(.skip).contains { if case .record(.breakEnded(_, .skipped, 0)) = $0 { true } else { false } })
        #expect(!h.send(.skip).isEmpty && h.scheduler.skipsAheadRemaining == 0)
        #expect(!h.scheduler.skipAvailable && h.send(.skip).isEmpty)
        // A break already on screen can still be skipped (Balanced: after 5 s).
        h.advance(1200); h.advance(5)
        #expect(h.scheduler.skipAvailable)
        // The count survives a relaunch the same day.
        let snap = h.scheduler.snapshot(wall: h.clock.wall)
        let restored = Scheduler(settings: settings, calendar: berlin, now: h.input, launch: .restore(snap))
        #expect(restored.skipsAheadRemaining == 0)
        // The next day starts fresh.
        h.advance(30)
        h.setWall(date("2026-12-15 09:00:00")); h.advance(1)
        #expect(h.scheduler.skipsAheadRemaining == 2 && h.scheduler.skipAvailable)
    }

    @Test func skipAheadSurvivesSafeModeAndUsesTheCommandsDay() {
        var settings = GazeSettings(); settings.skipAheadLimit = 2
        var h = Harness(settings: settings)
        h.advance(1); h.send(.skip)
        let snap = h.scheduler.snapshot(wall: h.clock.wall)
        let safe = Scheduler(settings: settings, calendar: berlin, now: h.input, launch: .safeMode, stored: snap)
        #expect(safe.snapshot(wall: h.clock.wall).skipsAhead == 1)
        // A skip sent after midnight, before any tick, counts for the new day.
        h.setWall(date("2026-12-15 00:00:01")); h.send(.skip); h.advance(1)
        #expect(h.scheduler.skipsAheadRemaining == 1)
    }

    @Test func noSkipAheadLimitByDefault() {
        var h = Harness(settings: GazeSettings())
        h.advance(1)
        for _ in 0..<5 { #expect(!h.send(.skip).isEmpty) }
        #expect(h.scheduler.skipsAheadRemaining == nil)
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
        h.send(.snooze(300)); #expect(h.scheduler.secondsUntilDue == 360) // the warning toast still snoozes
        h.advance(300)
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
        #expect(startedBreak(h3.send(.customBreak(1, .demo))) == BreakInfo(kind: .custom, total: 5, remaining: 5, skip: .anytime, endEarlyAt: 4, snoozable: false))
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

    @Test func customBreakIsNotSnoozable() {
        var h = Harness(settings: .preset(.balanced)); h.advance(100)
        h.send(.customBreak(30, .demo))
        #expect(h.send(.snooze(300)).isEmpty)
        #expect(isOnBreak(h.scheduler.state))
        #expect(h.scheduler.secondsUntilDue == 1100); #expect(h.scheduler.snoozesRemaining == 3)
    }

    @Test func skippedCustomBreakStillGetsMinimumWarning() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1197)
        #expect(h.scheduler.state == .countdown(3))
        h.send(.customBreak(60, .ui)); h.advance(5)
        let e = h.send(.skip)
        #expect(e.contains(.showToast(.short, secondsLeft: 15)))
        #expect(h.scheduler.state == .warning(secondsLeft: 15))
    }

    @Test func timedPauseExpiresOnMonotonicTimeNotWallClock() {
        var h = Harness(settings: .preset(.balanced)); h.advance(100)
        h.send(.pause(.minutes(15)))
        h.setWall(h.clock.wall.addingTimeInterval(-3600))
        h.advance(900)
        #expect(h.scheduler.state == .working)
    }

    @Test func snoozeFromBreakPanelEndsBreakAsSnoozed() {
        var h = Harness(settings: .preset(.deepFocus)); h.advance(2700)
        let e = h.send(.snooze(300))
        #expect(e.contains(.endBreak(.snoozed)))
        #expect(e.filter { if case .record = $0 { true } else { false } } == [.record(.snoozed)]) // no break outcome, only the snooze
        #expect(h.scheduler.state == .working)
        #expect(h.scheduler.secondsUntilDue == 300); #expect(h.scheduler.snoozesRemaining == 2)
        h.advance(300); h.advance(30) // the same short break, taken
        h.advance(2700); h.advance(30); h.advance(2700); h.advance(30)
        #expect(h.scheduler.nextBreakKind == .long) // the snooze did not count as a short break
    }

    @Test func applyShorterIntervalRecomputesDue() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        var s = GazeSettings.preset(.balanced); s.workInterval = 900
        h.scheduler.apply(settings: s, at: h.input)
        #expect(h.scheduler.secondsUntilDue == 300); #expect(h.scheduler.state == .working)
    }

    @Test func applyIntervalAlreadyPastGivesMinimumWarning() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1000)
        var s = GazeSettings.preset(.balanced); s.workInterval = 900
        let e = h.scheduler.apply(settings: s, at: h.input)
        #expect(h.scheduler.state == .warning(secondsLeft: 15))
        #expect(e.contains(.showToast(.short, secondsLeft: 15)))
    }

    @Test func applyLeavesBreakInProgressAlone() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1205)
        var s = GazeSettings.preset(.balanced); s.workInterval = 900; s.shortBreak = 60
        #expect(h.scheduler.apply(settings: s, at: h.input).isEmpty)
        #expect(h.advance(15).contains(.endBreak(.taken)))
        #expect(h.scheduler.secondsUntilDue == 900)
    }

    @Test func stopDuringUncreditedCustomBreakShowsNoToast() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1150)
        h.send(.customBreak(60, .ui))
        let e = h.send(.stop)
        #expect(e.contains(.endBreak(.skipped)))
        #expect(!e.contains { if case .showToast = $0 { true } else { false } })
        #expect(!e.contains(.playSound(.headsUp)))
        #expect(h.scheduler.state == .stopped)
    }

    @Test func snoozeIsAtLeastOneMinute() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1140)
        h.send(.snooze(10)); #expect(h.scheduler.secondsUntilDue == 120)
    }

    @Test func applyUnrelatedChangeKeepsCountdown() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1197)
        var s = GazeSettings.preset(.balanced); s.maxSnoozes = 5
        #expect(h.scheduler.apply(settings: s, at: h.input).isEmpty)
        #expect(h.scheduler.state == .countdown(3))
    }

    @Test func startBreakNowIsNotSnoozable() {
        var h = Harness(settings: .preset(.balanced)); h.advance(100)
        #expect(startedBreak(h.send(.startBreakNow))?.snoozable == false)
        #expect(h.send(.snooze(300)).isEmpty)
        #expect(isOnBreak(h.scheduler.state))
        #expect(h.scheduler.secondsUntilDue == 1100); #expect(h.scheduler.snoozesRemaining == 3)
    }

    @Test func applyLongerIntervalDuringWarningHidesToast() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1150)
        var s = GazeSettings.preset(.balanced); s.workInterval = 1800
        let e = h.scheduler.apply(settings: s, at: h.input)
        #expect(e.contains(.hideToast)); #expect(h.scheduler.state == .working)
        #expect(h.scheduler.secondsUntilDue == 650)
    }

    @Test func applyStayingInWarningDoesNotRepeatToast() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1160) // 40 s left
        var s = GazeSettings.preset(.balanced); s.workInterval = 1190
        let e = h.scheduler.apply(settings: s, at: h.input)
        #expect(!e.contains { if case .showToast = $0 { true } else { false } })
        #expect(!e.contains(.playSound(.headsUp)))
        #expect(h.scheduler.state == .warning(secondsLeft: 30))
    }

    @Test func applyLongerIntervalDuringCountdownHidesCountdown() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1197)
        var s = GazeSettings.preset(.balanced); s.workInterval = 1210
        let e = h.scheduler.apply(settings: s, at: h.input)
        #expect(e.contains(.hideCountdown)); #expect(h.scheduler.state == .warning(secondsLeft: 13))
    }

    @Test func applyShorterIntervalDuringCountdownNeverAddsTime() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1197)
        var s = GazeSettings.preset(.balanced); s.workInterval = 900
        h.scheduler.apply(settings: s, at: h.input)
        #expect(h.scheduler.state == .countdown(3))
    }

    // MARK: - Final review fixes

    @Test func breakPanelSnoozeNeedsSettingAndSnoozesLeft() {
        var s = GazeSettings.preset(.balanced); s.snoozeOnlyDuringWarning = true
        var h = Harness(settings: s)
        #expect(startedBreak(h.advance(1200))?.snoozable == false)
        var h2 = Harness(settings: .preset(.balanced))
        h2.advance(1140); h2.send(.snooze(60)); h2.send(.snooze(60)); h2.send(.snooze(60))
        #expect(h2.scheduler.snoozesRemaining == 0)
        #expect(startedBreak(h2.advance(240))?.snoozable == false) // each snooze adds 60 s to the due
    }

    @Test func shortCustomBreakDoesNotResetWork() {
        var h = Harness(settings: .preset(.balanced)); h.advance(100)
        h.send(.snooze(300))
        h.send(.customBreak(5, .demo)); h.advance(5) // a 5 s preview, under the 20 s short break
        #expect(h.scheduler.activeWorkSeconds == 100); #expect(h.scheduler.snoozesRemaining == 2)
        h.send(.customBreak(20, .demo)); h.advance(20)
        #expect(h.scheduler.activeWorkSeconds == 0); #expect(h.scheduler.snoozesRemaining == 3)
    }

    @Test func startBreakNowUsesDifficultySkipPolicy() {
        var s = GazeSettings.preset(.balanced); s.difficulty = .hardcore
        var h = Harness(settings: s); h.advance(100)
        let b = startedBreak(h.send(.startBreakNow))
        #expect(b?.skip == SkipPolicy.none); #expect(b?.endEarlyAt == nil)
        var h2 = Harness(settings: s)
        #expect(startedBreak(h2.send(.customBreak(120, .ui)))?.skip == .after(5)) // custom stays skippable
    }

    @Test func urlStartedNextBreakStaysSkippableInHardcore() {
        var s = GazeSettings.preset(.balanced); s.difficulty = .hardcore
        var h = Harness(settings: s); h.advance(100)
        let b = startedBreak(h.send(.startNextBreak(.url)))
        #expect(b?.skip == .after(5)); #expect(b?.total == s.shortBreak); #expect(b?.kind == .short)
    }

    @Test func skipOutsideBreakSkipsNextBreak() {
        var h = Harness(settings: .preset(.deepFocus)); h.advance(2650) // warning
        #expect(h.scheduler.skipAvailable)
        let e = h.send(.skip)
        #expect(e.contains(.hideToast))
        #expect(e.contains(.record(.breakEnded(.short, .skipped, 0))))
        #expect(e.contains(.persist))
        #expect(h.scheduler.state == .working); #expect(h.scheduler.secondsUntilDue == 2700)
        h.send(.skip); h.send(.skip)
        #expect(h.scheduler.nextBreakKind == .long)
        #expect(h.send(.skip).contains(.record(.breakEnded(.long, .skipped, 0))))
        #expect(h.scheduler.nextBreakKind == .short)
    }

    @Test func skipOutsideBreakIsRefusedInHardcoreAndWhenPaused() {
        var s = GazeSettings.preset(.balanced); s.difficulty = .hardcore
        var h = Harness(settings: s); h.advance(100)
        #expect(!h.scheduler.skipAvailable)
        #expect(h.send(.skip).isEmpty); #expect(h.scheduler.activeWorkSeconds == 100)
        var h2 = Harness(settings: .preset(.balanced)); h2.advance(100)
        h2.send(.pause(.indefinitely))
        #expect(!h2.scheduler.skipAvailable)
        #expect(h2.send(.skip).isEmpty)
        h2.send(.resume); h2.send(.stop)
        #expect(!h2.scheduler.skipAvailable)
    }

    @Test func skipAvailableOnBreakFollowsSkipPolicy() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1200)
        #expect(!h.scheduler.skipAvailable) // Balanced: wait 5 s
        h.advance(5); #expect(h.scheduler.skipAvailable)
    }
}
