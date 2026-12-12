import Foundation
import Testing
@testable import GazeCore

private func lock(_ h: Harness) -> Activity { Activity(events: [.init(kind: .lock, mono: h.mono)]) }
private func unlock(_ h: Harness) -> Activity { Activity(events: [.init(kind: .unlock, mono: h.mono)]) }

private func showsWarningOrBreak(_ effects: [Effect]) -> Bool {
    effects.contains {
        switch $0 {
        case .showToast, .showCountdown, .startBreak: true
        default: false
        }
    }
}

private func naturalBreaks(_ effects: [Effect]) -> [Effect] {
    effects.filter { if case .record(.naturalBreak) = $0 { true } else { false } }
}

/// Takes `n` scheduled breaks in full.
private func takeBreaks(_ h: inout Harness, _ n: Int) {
    for _ in 0..<n {
        h.advance(Int(h.scheduler.secondsUntilDue))
        if case .onBreak(let info) = h.scheduler.state { h.advance(Int(info.remaining)) }
    }
}

struct SchedulerAwayTests {
    @Test func idleBackdatesAwayAndRemovesAccruedWork() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        for i in 1...180 { h.advance(1, Activity(idleSeconds: TimeInterval(i))) }
        #expect(h.scheduler.activeWorkSeconds == 600)
    }

    @Test func lockAwayCreditsShortBreak() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        h.advance(1, lock(h)); h.advance(29)
        let e = h.advance(1, unlock(h))
        #expect(e.contains(.record(.naturalBreak(.short, 30)))); #expect(h.scheduler.secondsUntilDue == 1200)
        #expect(h.scheduler.lastAway == AwayRecord(duration: 30, credited: .short, undoable: true))
    }

    @Test func shortAwayCreditsNothing() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        h.advance(1, lock(h)); h.advance(9)
        let e = h.advance(1, unlock(h))
        #expect(naturalBreaks(e).isEmpty)
        #expect(h.scheduler.activeWorkSeconds == 600)
        #expect(h.scheduler.lastAway == nil) // only credited aways are recorded
        h.advance(5)
        #expect(h.scheduler.activeWorkSeconds == 605)
    }

    @Test func longAwayCreditsLongAndResetsCycle() {
        var h = Harness(settings: .preset(.deepFocus)); takeBreaks(&h, 2)
        h.advance(100)
        h.advance(1, lock(h)); h.advance(299)
        let e = h.advance(1, unlock(h))
        #expect(e.contains(.record(.naturalBreak(.long, 300))))
        #expect(h.scheduler.nextBreakKind == .short)
        #expect(h.scheduler.secondsUntilDue == 2700)
    }

    @Test func midAwayKeepsLongNext() {
        var h = Harness(settings: .preset(.deepFocus)); takeBreaks(&h, 3)
        #expect(h.scheduler.nextBreakKind == .long)
        h.advance(100)
        h.advance(1, lock(h)); h.advance(59)
        let e = h.advance(1, unlock(h))
        #expect(e.contains(.record(.naturalBreak(.short, 60))))
        #expect(h.scheduler.nextBreakKind == .long)
        #expect(h.scheduler.secondsUntilDue == 2700)
    }

    @Test func breakDueWhileAwayShowsNothing() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1190) // inside the warning
        let away = h.advance(1, lock(h)) + h.advance(59)
        #expect(!showsWarningOrBreak(away))
        #expect(away.contains(.hideToast)) // the toast dissolves while away
        #expect(h.scheduler.state == .working)
        let e = h.advance(1, unlock(h))
        #expect(e.contains(.record(.naturalBreak(.short, 60))))
        #expect(!showsWarningOrBreak(e))
        #expect(h.scheduler.secondsUntilDue == 1200)
    }

    @Test func uncreditedReturnNearDueGets15sWarning() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1197) // countdown, 3 s left
        let away = h.advance(1, lock(h)) + h.advance(9)
        #expect(!showsWarningOrBreak(away))
        #expect(away.contains(.hideCountdown))
        let e = h.advance(1, unlock(h)) // 10 s away: less than the 20 s short break
        #expect(naturalBreaks(e).isEmpty)
        #expect(e.contains(.showToast(.short, secondsLeft: 15)))
        #expect(h.scheduler.state == .warning(secondsLeft: 15))
    }

    @Test func videoPreventsIdleAway() {
        var h = Harness(settings: .preset(.balanced)); h.advance(100)
        for i in 1...400 { h.advance(1, Activity(idleSeconds: TimeInterval(i), softReasons: [.video(app: "Safari")])) }
        #expect(h.scheduler.activeWorkSeconds == 500)
    }

    @Test func meetingPreventsIdleAway() {
        var h = Harness(settings: .preset(.balanced)); h.advance(100)
        for i in 1...200 { h.advance(1, Activity(idleSeconds: TimeInterval(i), hardReasons: [.camera(device: "FaceTime HD")])) }
        #expect(h.scheduler.activeWorkSeconds == 300)
    }

    @Test func sleepWithWakeKeypressCountsFully() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        // The system sleeps right at this tick.
        h.advance(1, Activity(events: [.init(kind: .willSleep, mono: h.mono + 1)]))
        let e = h.jump(3600, idle: 0, events: [.didWake])
        #expect(e.contains(.record(.naturalBreak(.short, 3600)))) // balanced has no long
    }

    @Test func sleepAndWakeDrainedInOneTick() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        let slept = h.mono
        h.clock.advance(500)
        h.activity = Activity(events: [.init(kind: .willSleep, mono: slept), .init(kind: .didWake, mono: h.mono)])
        let e = h.scheduler.tick(h.input)
        #expect(e.contains(.record(.naturalBreak(.short, 500))))
    }

    @Test func hangGapUsesIdle() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        h.jump(30, idle: 2)
        #expect(h.scheduler.activeWorkSeconds == 628)
    }

    @Test func hangGapAcrossWarningWindowStillWarns() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1100) // 100 s left, no toast yet
        let e = h.jump(120, idle: 0) // typing through a 2-minute hang
        #expect(!e.contains { if case .startBreak = $0 { true } else { false } })
        #expect(e.contains(.showToast(.short, secondsLeft: 15)))
        #expect(h.scheduler.state == .warning(secondsLeft: 15))
    }

    @Test func driftDuringVideoIsNotAway() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        h.jump(10, idle: 500, soft: [.video(app: "Safari")])
        #expect(h.scheduler.activeWorkSeconds == 610)
    }

    @Test func sleepAfterBackdatedIdleKeepsEarlierStart() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        for i in 1...199 { h.advance(1, Activity(idleSeconds: TimeInterval(i))) }
        // Idle 200 (away since t=600), and the Mac sleeps at this tick.
        h.advance(1, Activity(idleSeconds: 200, events: [.init(kind: .willSleep, mono: h.mono + 1)]))
        let e = h.jump(100, idle: 0, events: [.didWake])
        #expect(e.contains(.record(.naturalBreak(.short, 300))))
        #expect(h.scheduler.lastAway?.duration == 300)
    }

    @Test func undoRestoresWorkAndCycle() {
        var h = Harness(settings: .preset(.deepFocus)); takeBreaks(&h, 1); h.advance(600)
        h.advance(1, lock(h)); h.advance(29)
        h.advance(1, unlock(h))
        #expect(h.scheduler.activeWorkSeconds == 0)
        h.send(.undoLastAway)
        #expect(h.scheduler.activeWorkSeconds == 600)
        #expect(h.scheduler.secondsUntilDue == 2100)
        #expect(h.scheduler.lastAway?.undoable == false)
        // The cycle went back from 2 to 1: two more shorts before the long.
        takeBreaks(&h, 1)
        #expect(h.scheduler.nextBreakKind == .short)
        takeBreaks(&h, 1)
        #expect(h.scheduler.nextBreakKind == .long)
    }

    @Test func secondUndoIsNoOp() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        h.advance(1, lock(h)); h.advance(29); h.advance(1, unlock(h))
        h.send(.undoLastAway)
        h.advance(10)
        #expect(h.send(.undoLastAway).isEmpty)
        #expect(h.scheduler.activeWorkSeconds == 610)
    }

    @Test func lockDuringBreakEndsBreakNormally() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1200)
        guard case .onBreak = h.scheduler.state else { Issue.record("no break"); return }
        let e = h.advance(1, lock(h)) + h.advance(19)
        #expect(e.contains(.endBreak(.taken)))
        #expect(e.contains(.record(.breakEnded(.short, .taken, 20))))
        h.advance(60)
        let back = h.advance(1, unlock(h))
        #expect(back.contains(.record(.naturalBreak(.short, 60))))
    }

    @Test func lockAndUnlockWithinBreakCreditsNothing() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1200)
        h.advance(1, lock(h)); h.advance(5)
        let e = h.advance(1, unlock(h)) + h.advance(13)
        #expect(naturalBreaks(e).isEmpty)
        #expect(e.contains(.endBreak(.taken)))
    }

    // MARK: - Review fixes

    @Test func idleDuringCustomBreakEndedEarlyIsNotCreditedAgain() {
        var h = Harness(settings: .preset(.balanced))
        h.send(.customBreak(600, .ui))
        for i in 1...500 { h.advance(1, Activity(idleSeconds: TimeInterval(i))) }
        #expect(h.send(.endEarly).contains(.record(.breakEnded(.custom, .endedEarly, 500))))
        #expect(naturalBreaks(h.advance(1, Activity(idleSeconds: 0))).isEmpty)
    }

    @Test func idleDuringLongBreakEndedEarlyIsNotCreditedAgain() {
        var h = Harness(settings: .preset(.deepFocus)); takeBreaks(&h, 3)
        h.advance(2700)
        guard case .onBreak(let info) = h.scheduler.state, info.kind == .long else { Issue.record("no long break"); return }
        for i in 1...240 { h.advance(1, Activity(idleSeconds: TimeInterval(i))) } // 80% of 300 s
        #expect(h.send(.endEarly).contains(.endBreak(.endedEarly)))
        #expect(naturalBreaks(h.advance(1, Activity(idleSeconds: 0))).isEmpty)
        #expect(h.scheduler.nextBreakKind == .short)
    }

    @Test func idleAcrossSnoozedBreakIsNotCredited() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1030)
        for i in 1...185 { h.advance(1, Activity(idleSeconds: TimeInterval(i))) } // break starts at idle 170, away at 180
        guard case .onBreak = h.scheduler.state else { Issue.record("no break"); return }
        #expect(h.send(.snooze(60)).contains(.endBreak(.snoozed)))
        #expect(naturalBreaks(h.advance(1, Activity(idleSeconds: 0))).isEmpty)
    }

    @Test func hangDuringCountdownMovesBackToWarning() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1197)
        #expect(h.scheduler.state == .countdown(3))
        let e = h.jump(8, idle: 0)
        #expect(e.contains(.hideCountdown))
        #expect(!e.contains { if case .showToast = $0 { true } else { false } })
        #expect(h.scheduler.state == .warning(secondsLeft: 15))
    }

    @Test func hangDuringWarningKeepsTheToast() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1150)
        #expect(h.scheduler.state == .warning(secondsLeft: 50))
        #expect(h.jump(7, idle: 0).isEmpty)
        #expect(h.scheduler.state == .warning(secondsLeft: 43))
    }

    @Test func unlockEndsAwayEvenIfAnEndEventWasLost() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        h.advance(1, Activity(events: [.init(kind: .screensaverStart, mono: h.mono), .init(kind: .lock, mono: h.mono)]))
        h.advance(29)
        #expect(h.advance(1, unlock(h)).contains(.record(.naturalBreak(.short, 30))))
    }

    @Test func uncreditedAwayKeepsTheCreditedRecordAndUndo() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        h.advance(1, lock(h)); h.advance(29); h.advance(1, unlock(h))
        h.advance(100)
        h.advance(1, lock(h)); h.advance(9); h.advance(1, unlock(h))
        #expect(h.scheduler.lastAway == AwayRecord(duration: 30, credited: .short, undoable: true))
        h.send(.undoLastAway)
        #expect(h.scheduler.activeWorkSeconds == 600)
    }

    @Test func undoIsGoneAfterATakenBreak() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        h.advance(1, lock(h)); h.advance(29); h.advance(1, unlock(h))
        takeBreaks(&h, 1)
        #expect(h.send(.undoLastAway).isEmpty)
        #expect(h.scheduler.secondsUntilDue == 1200)
    }

    @Test func creditWhileDeferredReturnsToWorking() {
        var h = Harness(settings: .preset(.balanced)); h.advance(600)
        h.scheduler.state = .deferred([.video(app: "Safari")])
        h.advance(1, lock(h)); h.advance(29)
        #expect(h.advance(1, unlock(h)).contains(.record(.naturalBreak(.short, 30))))
        #expect(h.scheduler.state == .working)
    }
}
