import Foundation
import Testing
@testable import GazeCore

/// Every day 10:30, 600 s. The Harness starts Monday 2026-12-14 10:00:00 Berlin.
private let lunch = PlannedBreak(name: "Lunch", symbol: "fork.knife", start: DateComponents(hour: 10, minute: 30),
                                 duration: 600, days: Set(1...7))

private func settings(_ edit: (inout GazeSettings) -> Void = { _ in }) -> GazeSettings {
    var s = GazeSettings.preset(.balanced); s.plannedBreaks = [lunch]; edit(&s); return s
}

/// Office hours Monday 08:00–10:15, so the planned break falls outside them.
private func outsideHours(_ s: inout GazeSettings) {
    s.officeHours = OfficeHours(enabled: true, days: [2], start: .init(hour: 8, minute: 0), end: .init(hour: 10, minute: 15))
}

private func starts(_ effects: [Effect], _ kind: BreakKind? = nil) -> [BreakInfo] {
    effects.compactMap { if case .startBreak(let i) = $0, kind == nil || i.kind == kind { i } else { nil } }
}

private func prompts(_ effects: [Effect]) -> [PlannedPrompt] {
    effects.compactMap { if case .showPlannedPrompt(let p) = $0 { p } else { nil } }
}

private func plannedRecords(_ effects: [Effect]) -> [PlannedOutcome] {
    effects.compactMap { if case .record(.planned(lunch.id, let o)) = $0 { o } else { nil } }
}

private func prompt(_ remaining: TimeInterval) -> Effect {
    .showPlannedPrompt(PlannedPrompt(id: lunch.id, name: "Lunch", symbol: "fork.knife", remaining: remaining))
}

private func event(_ kind: AwayEvent.Kind, _ h: Harness) -> Activity { Activity(events: [.init(kind: kind, mono: h.mono)]) }

private func naturalBreaks(_ effects: [Effect]) -> [Effect] {
    effects.filter { if case .record(.naturalBreak) = $0 { true } else { false } }
}

private let zoom = Activity(hardReasons: [.meeting(app: "zoom.us")])

/// Sleeps at 10:25:00 and wakes `minutes` later with one tick.
private func sleepAndWake(at wake: Int) -> (Harness, [Effect]) {
    var h = Harness(settings: settings()); h.advance(1499)
    h.advance(1, event(.willSleep, h)) // 10:25:00
    let e = h.jump(wake * 60 - 1500, idle: 0, events: [.didWake])
    return (h, e)
}

struct SchedulerPlannedTests {
    @Test func warnsThenStartsAtStart() throws {
        var h = Harness(settings: settings())
        let warn = h.advance(1740) // through 10:29:00
        #expect(warn.contains(.showToast(.planned, secondsLeft: 60)))
        #expect(starts(warn).isEmpty)
        #expect(h.scheduler.warningKind == .planned)
        #expect(h.scheduler.plannedWarning?.id == lunch.id && h.scheduler.plannedWarning?.secondsLeft == 60)
        #expect(h.scheduler.nextPlanned?.start == date("2026-12-14 10:30:00"))
        let e = h.advance(61) // through 10:30:01
        let info = try #require(starts(e, .planned).first)
        #expect(info.total == 600 && info.skip == .after(5))
        #expect(e.contains(.showCountdown(1, .planned)))
    }

    @Test func commandBreakDuringHeadsUpDropsPlannedWarningAtOnce() {
        var h = Harness(settings: settings()); _ = h.advance(1740) // planned heads-up running
        #expect(h.scheduler.plannedWarning != nil)
        _ = h.send(.startBreakNow)
        #expect(h.scheduler.plannedWarning == nil)
        #expect(h.scheduler.warningKind != .planned)
    }

    @Test func hardcoreStillSkippable() throws {
        var h = Harness(settings: settings { $0.difficulty = .hardcore })
        let info = try #require(starts(h.advance(1801), .planned).first)
        #expect(info.skip == .after(5))
    }

    @Test func takenCreditsRegularCycle() {
        var h = Harness(settings: settings()); h.advance(1800)
        let e = h.advance(600)
        #expect(plannedRecords(e) == [.taken])
        #expect(h.scheduler.secondsUntilDue == 1200)
        #expect(h.scheduler.state == .working)
    }

    @Test func regularDueWithinTenMinutesIsSuppressed() {
        var h = Harness(settings: settings())
        var e = h.advance(1200) // regular due 10:20
        #expect(h.scheduler.state == .deferred([.planned(name: "Lunch")]))
        e += h.advance(599) // through 10:29:59
        #expect(!e.contains { if case .showToast(.short, _) = $0 { true } else { false } })
        #expect(starts(e).isEmpty)
        #expect(!e.contains { if case .overtimeNudge = $0 { true } else { false } })
        let start = h.advance(1)
        #expect(starts(start, .planned).count == 1) // 10:30:00
        // Waiting for a planned break is not Smart Pause deferral.
        #expect(!(e + start).contains { if case .record(.deferred) = $0 { true } else { false } })
    }

    @Test func skippedPlannedReschedulesRegularIn15s() {
        var h = Harness(settings: settings()); h.advance(1806) // 10:30:06
        let e = h.send(.skip)
        #expect(e.contains(.showToast(.short, secondsLeft: 15)))
        #expect(plannedRecords(e) == [.skipped])
        #expect(h.scheduler.state == .warning(secondsLeft: 15))
    }

    @Test func reasonDefersThenGraceThenPrompt() {
        var h = Harness(settings: settings()); h.advance(1789) // 10:29:49
        var e = h.advance(310, zoom) // reason 10:29:50–10:35:00
        e += h.advance(120) // through 10:36:59
        #expect(starts(e).isEmpty && prompts(e).isEmpty)
        #expect(h.advance(1).contains(prompt(180))) // 10:37:00
        let open = h.advance(30) // through 10:37:30: exactly 150 s (25%) left, not below the line
        #expect(!open.contains(.hidePlannedPrompt) && starts(open).isEmpty)
        let closed = h.advance(1) // 10:37:31: 149 s left < 150 s
        #expect(closed.contains(.hidePlannedPrompt))
        #expect(plannedRecords(closed) == [.skipped])
        #expect(closed.contains(.showToast(.short, secondsLeft: 15))) // the held regular break, at once
        #expect(h.scheduler.state == .warning(secondsLeft: 15))
    }

    @Test func underQuarterLeftSkipsSilently() {
        var h = Harness(settings: settings()); h.advance(1789)
        var e = h.advance(490, zoom) // reason until 10:38:00
        e += h.advance(600)
        #expect(prompts(e).isEmpty)
        #expect(plannedRecords(e) == [.skipped])
        #expect(starts(e, .planned).isEmpty)
    }

    @Test func awayWholeWindowAutoCompletes() {
        var h = Harness(settings: settings()); h.advance(1739)
        var e = h.advance(1, event(.lock, h)) // 10:29:00
        e += h.advance(719)
        e += h.advance(1, event(.unlock, h)) // 10:41:00
        #expect(plannedRecords(e) == [.autoCompleted])
        #expect(starts(e, .planned).isEmpty && prompts(e).isEmpty)
        // The window owns the away up to 10:40:00; only 10:40:00–10:40:59 (59 s ≥ short break 20 s) is a natural break.
        // So the cycle advances twice: once for the planned break, once for the 59 s after it.
        #expect(naturalBreaks(e) == [.record(.naturalBreak(.short, 59))])
        #expect(h.scheduler.cycleCount == 2)
        #expect(h.scheduler.lastAway == AwayRecord(duration: 59, credited: .short, undoable: true))
    }

    @Test func returnJustAfterWindowAdvancesCycleOnce() {
        var h = Harness(settings: settings()); h.advance(1739)
        var e = h.advance(1, event(.lock, h)) // 10:29:00
        e += h.advance(669)
        e += h.advance(1, event(.unlock, h)) // 10:40:10; away after the window 9 s < short break
        #expect(plannedRecords(e) == [.autoCompleted])
        #expect(naturalBreaks(e).isEmpty)
        #expect(h.scheduler.cycleCount == 1)
    }

    @Test func sleepThroughWholeWindowCreditsOnlyAfterIt() {
        let (h, e) = sleepAndWake(at: 41) // 10:25:00–10:41:00, no tick inside the window
        #expect(plannedRecords(e) == [.autoCompleted])
        #expect(naturalBreaks(e) == [.record(.naturalBreak(.short, 60))]) // 10:40:00–10:41:00 only
        #expect(h.scheduler.cycleCount == 2)
    }

    @Test func sleepOverWindowEndWithoutFullCoverIsAllNatural() {
        var h = Harness(settings: settings()); h.advance(1789)
        h.advance(310, zoom) // reason 10:29:50–10:35:00 keeps the planned break from starting
        h.advance(1, Activity(events: [.init(kind: .willSleep, mono: h.mono)], hardReasons: zoom.hardReasons)) // 10:35:00, stamped 10:34:59
        let e = h.jump(900, idle: 0, events: [.didWake]) // 10:50:00
        // Away covered 10:34:59–10:40:00 of the window (301 s < 600 s): skipped, so the whole 901 s away is a natural break.
        #expect(plannedRecords(e) == [.skipped])
        #expect(naturalBreaks(e) == [.record(.naturalBreak(.short, 901))])
    }

    @Test func partialAwayIsNotAlsoNatural() throws {
        var h = Harness(settings: settings()); h.advance(1739)
        var e = h.advance(1, event(.lock, h)) // 10:29:00, lock stamped 10:28:59
        e += h.advance(239)
        e += h.advance(1, event(.unlock, h)) // 10:33:00, unlock stamped 10:32:59
        // Only the 61 s before the window is natural; 10:30:00–10:32:59 belongs to the planned break.
        #expect(naturalBreaks(e) == [.record(.naturalBreak(.short, 61))])
        #expect(e.contains(prompt(420)))
        let info = try #require(starts(h.send(.plannedStart(lunch.id)), .planned).first)
        #expect(info.total == 420)
    }

    @Test func sleepThroughStartPromptsOnWake() {
        let (_, e) = sleepAndWake(at: 34)
        #expect(e.contains(prompt(360)))
        #expect(starts(e).isEmpty)
    }

    @Test func sleepDuringHeadsUpNeverStartsWithoutWarning() {
        var h = Harness(settings: settings()); h.advance(1769)
        h.advance(1, event(.willSleep, h)) // 10:29:30, heads-up showing
        let e = h.jump(270, idle: 0, events: [.didWake]) // 10:34:00
        #expect(starts(e).isEmpty)
        #expect(e.contains(prompt(360)))
    }

    @Test func promptStartRunsRemaining() throws {
        var (h, _) = sleepAndWake(at: 34)
        let e = h.send(.plannedStart(lunch.id))
        #expect(e.contains(.hidePlannedPrompt))
        let info = try #require(starts(e, .planned).first)
        #expect(info.total == 360)
    }

    @Test func promptSnoozeRepromptsAfterFiveMinutes() {
        var (h, e) = sleepAndWake(at: 31)
        #expect(e.contains(prompt(540)))
        #expect(h.send(.plannedSnooze(lunch.id)).contains(.hidePlannedPrompt))
        #expect(prompts(h.advance(299)).isEmpty) // through 10:35:59
        #expect(h.advance(1).contains(prompt(240))) // 10:36:00
    }

    @Test func snoozePastQuarterLineSkipsSilently() {
        var (h, e) = sleepAndWake(at: 34)
        #expect(e.contains(prompt(360)))
        h.send(.plannedSnooze(lunch.id))
        let after = h.advance(300) // through 10:39:00
        #expect(prompts(after).isEmpty)
        #expect(plannedRecords(after) == [.skipped])
    }

    @Test func skipTodayResolvesForTheDay() {
        var h = Harness(settings: settings()); h.advance(1770) // 10:29:30
        let e = h.send(.plannedSkipToday(lunch.id))
        #expect(plannedRecords(e) == [.skipped])
        #expect(e.contains(.hideToast))
        let rest = h.advance(930) // through 10:45:00
        #expect(prompts(rest).isEmpty && starts(rest, .planned).isEmpty)
        h.setWall(date("2026-12-15 10:28:00"))
        #expect(h.advance(60).contains(.showToast(.planned, secondsLeft: 60))) // Tuesday 10:29:00
    }

    @Test func notRunWhilePausedOrStopped() {
        for command in [Command.pause(.indefinitely), .stop] {
            var h = Harness(settings: settings())
            h.send(command)
            let e = h.advance(2460) // through 10:41:00
            #expect(starts(e).isEmpty && prompts(e).isEmpty)
            #expect(!e.contains { if case .showToast = $0 { true } else { false } })
        }
    }

    @Test func runsOutsideOfficeHours() {
        var h = Harness(settings: settings(outsideHours))
        h.advance(1200)
        #expect(h.scheduler.state == .outsideOfficeHours)
        #expect(h.advance(540).contains(.showToast(.planned, secondsLeft: 60))) // 10:29:00
        #expect(starts(h.advance(60), .planned).count == 1) // 10:30:00
        #expect(plannedRecords(h.advance(600)) == [.taken])
        #expect(h.scheduler.state == .outsideOfficeHours) // back where it was, not to work
    }

    @Test func lockOutsideOfficeHoursAutoCompletes() {
        var h = Harness(settings: settings(outsideHours)); h.advance(1739)
        var e = h.advance(1, event(.lock, h)) // 10:29:00
        e += h.advance(719)
        e += h.advance(1, event(.unlock, h)) // 10:41:00
        #expect(plannedRecords(e) == [.autoCompleted])
        #expect(starts(e).isEmpty)
    }

    @Test func resolvedSurvivesRestore() throws {
        var h = Harness(settings: settings()); h.advance(1770) // 10:29:30
        h.send(.plannedSkipToday(lunch.id))
        let data = try JSONEncoder().encode(h.scheduler.snapshot(wall: h.clock.wall))
        let snap = try JSONDecoder().decode(SchedulerSnapshot.self, from: data)
        var h2 = Harness(settings: settings(), wall: date("2026-12-14 10:31:00"))
        h2.scheduler = Scheduler(settings: settings(), calendar: berlin, now: h2.input, launch: .restore(snap),
                                 plannedResolved: snap.plannedResolved ?? [:])
        let e = h2.advance(540) // through 10:40:00
        // The regular break may run (skip today sends it to a 15 s warning); the planned one never starts again.
        #expect(starts(e, .planned).isEmpty && prompts(e).isEmpty)
    }

    @Test func abandonedPlannedBreakIsResolvedForTheDay() {
        var h = Harness(settings: settings()); h.advance(1860) // planned break since 10:30:00
        let stored = StoredState(snapshot: h.scheduler.snapshot(wall: h.clock.wall), cleanExit: true, uncleanExits: [])
        let (decision, _) = decideLaunch(stored: stored, now: date("2026-12-14 10:32:00"), shortBreak: 20)
        #expect(decision == .abandonBreak(stored.snapshot, .skipped))
        var h2 = Harness(settings: settings(), wall: date("2026-12-14 10:32:00"))
        h2.scheduler = Scheduler(settings: settings(), calendar: berlin, now: h2.input, launch: decision,
                                 plannedResolved: stored.snapshot.plannedResolved ?? [:])
        #expect(plannedRecords(h2.scheduler.launchEffects) == [.skipped]) // the quit still records the planned break
        let e = h2.advance(480)
        #expect(starts(e, .planned).isEmpty && prompts(e).isEmpty)
    }

    @Test func emergencyEndsPlannedBreak() {
        var h = Harness(settings: settings()); h.advance(1810)
        let e = h.send(.emergencyExit)
        #expect(e.contains(.endBreak(.emergency)))
        #expect(plannedRecords(e) == [.skipped])
        let rest = h.advance(300)
        #expect(starts(rest, .planned).isEmpty && prompts(rest).isEmpty)
    }
}

// MARK: - Final review: a planned break spanning the office start

@Test func plannedBreakAcrossOfficeStartStartsAFreshDay() {
    let s = settings { $0.officeHours = OfficeHours(enabled: true, days: [2], start: .init(hour: 10, minute: 35), end: .init(hour: 17, minute: 0)) }
    var h = Harness(settings: s); h.advance(1)
    #expect(h.scheduler.state == .outsideOfficeHours)
    h.scheduler.activeWork = 900; h.scheduler.dueAtWork = 1200; h.scheduler.cycleCount = 3 // yesterday's leftovers
    let e = h.advance(1800) // 10:30:01: the planned break runs
    #expect(starts(e, .planned).count == 1)
    h.advance(360) // 10:36:01, inside hours, break still running
    guard case .onBreak = h.scheduler.state else { Issue.record("break not running"); return }
    h.send(.skip)
    #expect(h.scheduler.state == .working)
    #expect(h.scheduler.activeWorkSeconds == 0 && h.scheduler.cycleCount == 0 && h.scheduler.secondsUntilDue == 1200)
}
