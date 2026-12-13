import Foundation
import Testing
@testable import GazeCore

private let now = date("2026-12-14 10:00:00")

private func snap(_ tag: String = "working", work: TimeInterval = 300, due: TimeInterval = 1200, cycle: Int = 1,
                  snoozes: Int = 1, info: BreakInfo? = nil, paused: Date? = nil, savedAt: Date = now - 10) -> SchedulerSnapshot {
    SchedulerSnapshot(stateTag: tag, activeWork: work, dueAtWork: due, cycleCount: cycle, snoozesUsed: snoozes,
                      breakInfo: info, breakElapsed: info?.elapsed, pausedUntil: paused, savedAt: savedAt)
}

private func stored(_ s: SchedulerSnapshot, clean: Bool, exits: [Date] = []) -> StoredState {
    StoredState(snapshot: s, cleanExit: clean, uncleanExits: exits)
}

private func restored(_ launch: LaunchDecision, settings: GazeSettings = GazeSettings(), wall: Date = now) -> Scheduler {
    Scheduler(settings: settings, calendar: berlin, now: TickInput(mono: 1000, wall: wall), launch: launch)
}

@Suite struct PersistenceTests {
    // MARK: - decideLaunch

    @Test func cleanShortDowntimeRestores() {
        let s = snap(savedAt: now - 10)
        #expect(decideLaunch(stored: stored(s, clean: true), now: now, shortBreak: 20).0 == .restore(s))
    }

    @Test func cleanLongDowntimeCreditsAway() {
        let s = snap(savedAt: now - 600)
        #expect(decideLaunch(stored: stored(s, clean: true), now: now, shortBreak: 20).0 == .creditAway(s, away: 600))
    }

    @Test func uncleanDuringBreakNeverRestores() {
        let snap = SchedulerSnapshot(stateTag: "onBreak", activeWork: 0, dueAtWork: 1200, cycleCount: 0, snoozesUsed: 0,
                                     breakInfo: .init(kind: .short, total: 20, remaining: 8, skip: .after(5), endEarlyAt: 16, snoozable: true),
                                     breakElapsed: 12, pausedUntil: nil, savedAt: now - 3)
        #expect(decideLaunch(stored: .init(snapshot: snap, cleanExit: false, uncleanExits: []), now: now, shortBreak: 20).0 == .abandonBreak(snap, .taken))
    }

    @Test func uncleanEarlyInBreakCountsAsSkipped() {
        let s = snap("onBreak", info: .init(kind: .short, total: 20, remaining: 15, skip: .anytime, endEarlyAt: 16, snoozable: true))
        #expect(decideLaunch(stored: stored(s, clean: false), now: now, shortBreak: 20).0 == .abandonBreak(s, .skipped))
    }

    @Test func uncleanInWarningCountdownOrHoldOffAbandons() {
        for tag in ["warning", "countdown", "holdingOff"] {
            #expect(decideLaunch(stored: stored(snap(tag), clean: false), now: now, shortBreak: 20).0 == .abandonBreak(snap(tag), .skipped))
        }
    }

    @Test func cleanExitDuringBreakAlsoAbandons() {
        let s = snap("onBreak", info: .init(kind: .short, total: 20, remaining: 5, skip: .anytime, endEarlyAt: 16, snoozable: true))
        #expect(decideLaunch(stored: stored(s, clean: true), now: now, shortBreak: 20).0 == .abandonBreak(s, .taken))
    }

    @Test func uncleanWhileWorkingUsesDowntimeRule() {
        let s = snap(savedAt: now - 5)
        let (d, exits) = decideLaunch(stored: stored(s, clean: false), now: now, shortBreak: 20)
        #expect(d == .restore(s))
        #expect(exits == [now])
    }

    @Test func uncleanExitSubtractsSnapshotSlackFromDowntime() {
        let s = snap(savedAt: now - 45) // up to 30 s of that was work after the last snapshot
        #expect(decideLaunch(stored: stored(s, clean: false), now: now, shortBreak: 20).0 == .restore(s))
        let s2 = snap(savedAt: now - 600)
        #expect(decideLaunch(stored: stored(s2, clean: false), now: now, shortBreak: 20).0 == .creditAway(s2, away: 570))
        #expect(decideLaunch(stored: stored(s, clean: true), now: now, shortBreak: 20).0 == .creditAway(s, away: 45))
    }

    @Test func twoUncleanWithinFiveMinutesIsSafeMode() {
        let (d, exits) = decideLaunch(stored: stored(snap(), clean: false, exits: [now - 120]), now: now, shortBreak: 20)
        #expect(d == .safeMode)
        #expect(exits == [now - 120, now])
    }

    @Test func oldUncleanExitsExpire() {
        let s = snap(savedAt: now - 5)
        let (d, exits) = decideLaunch(stored: stored(s, clean: false, exits: [now - 400]), now: now, shortBreak: 20)
        #expect(d == .restore(s))
        #expect(exits == [now])
        // A clean exit adds nothing, and the window still prunes.
        let (d2, exits2) = decideLaunch(stored: stored(s, clean: true, exits: [now - 400, now - 100]), now: now, shortBreak: 20)
        #expect(d2 == .restore(s))
        #expect(exits2 == [now - 100])
    }

    @Test func missingStateIsFresh() {
        let (d, exits) = decideLaunch(stored: nil, now: now, shortBreak: 20)
        #expect(d == .fresh && exits.isEmpty)
    }

    @Test func futureExitsArePrunedAndWindowEdgeCounts() {
        let s = snap(savedAt: now - 5)
        let (d, exits) = decideLaunch(stored: stored(s, clean: false, exits: [now + 600]), now: now, shortBreak: 20)
        #expect(d == .restore(s) && exits == [now])
        let (d2, exits2) = decideLaunch(stored: stored(s, clean: false, exits: [now - 300]), now: now, shortBreak: 20)
        #expect(d2 == .safeMode && exits2 == [now - 300, now])
    }

    @Test func futureSavedAtRestoresWithoutCredit() {
        let s = snap(savedAt: now + 3600)
        #expect(decideLaunch(stored: stored(s, clean: true), now: now, shortBreak: 20).0 == .restore(s))
    }

    // MARK: - StateStore

    @Test func corruptStateIsFresh() throws {
        let dir = tempDir()
        try Data("garbage".utf8).write(to: dir.appending(path: "state.json"))
        #expect(StateStore(directory: dir).load() == nil)
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        #expect(files.contains { $0.hasPrefix("state.json.bad-") })
        #expect(!files.contains("state.json"))
        #expect(decideLaunch(stored: nil, now: now, shortBreak: 20).0 == .fresh)
    }

    @Test func saveCreatesDirectoryAndRoundTrips() throws {
        let dir = tempDir().appending(path: "nested/support")
        let store = StateStore(directory: dir)
        #expect(store.load() == nil)
        let s = stored(snap("paused", info: nil, paused: now + 900), clean: false, exits: [now - 30])
        try store.save(s)
        #expect(store.load() == s)
    }

    @Test func missingOptionalKeysStillDecode() throws {
        let json = #"{"cleanExit":true,"snapshot":{"stateTag":"working","activeWork":300,"dueAtWork":1200,"savedAt":0}}"#
        let dir = tempDir()
        try Data(json.utf8).write(to: dir.appending(path: "state.json"))
        let st = try #require(StateStore(directory: dir).load())
        #expect(st.uncleanExits.isEmpty && st.cleanExit)
        #expect(st.snapshot.cycleCount == 0 && st.snapshot.snoozesUsed == 0 && st.snapshot.activeWork == 300)
        #expect(st.snapshot.breakInfo == nil && st.snapshot.pausedUntil == nil)
        #expect(st.snapshot.sessionWork == nil && st.snapshot.plannedOnBreak == nil) // fields added in v2
    }

    // MARK: - Snapshot and restore

    @Test func snapshotRoundTripsEachStateTag() throws {
        var h = Harness(settings: GazeSettings())
        h.advance(100)
        #expect(h.scheduler.snapshot(wall: h.clock.wall).stateTag == "working")
        h.advance(1040) // 60 s before due
        #expect(h.scheduler.snapshot(wall: h.clock.wall).stateTag == "warning")
        h.advance(56)
        #expect(h.scheduler.snapshot(wall: h.clock.wall).stateTag == "countdown")
        h.advance(10)
        let onBreak = h.scheduler.snapshot(wall: h.clock.wall)
        #expect(onBreak.stateTag == "onBreak" && onBreak.breakInfo?.kind == .short && onBreak.breakElapsed == onBreak.breakInfo?.elapsed)
        h.send(.stop)
        #expect(h.scheduler.snapshot(wall: h.clock.wall).stateTag == "stopped")
        h.send(.enterSafeMode)
        #expect(h.scheduler.snapshot(wall: h.clock.wall).stateTag == "safeMode")

        // Encoding is lossless.
        let s = snap("deferred")
        #expect(try JSONDecoder().decode(SchedulerSnapshot.self, from: JSONEncoder().encode(s)) == s)
    }

    @Test func restoreKeepsCountersAndWorkState() {
        let s = snap("working", work: 300, due: 1260, cycle: 2, snoozes: 1)
        let sch = restored(.restore(s))
        #expect(sch.state == .working && sch.activeWorkSeconds == 300 && sch.secondsUntilDue == 960)
        #expect(sch.cycleCount == 2 && sch.snoozesUsed == 1)
        #expect(sch.snapshot(wall: now).activeWork == 300)
    }

    @Test func warningLikeStatesRestoreAsWorkingWithFloor() {
        for tag in ["warning", "countdown", "deferred", "holdingOff"] {
            let sch = restored(.restore(snap(tag, work: 1198, due: 1200)))
            #expect(sch.state == .working)
            #expect(sch.secondsUntilDue == 15)
        }
    }

    @Test func restoredWarningShowsToastOnFirstTick() {
        var sch = restored(.restore(snap("warning", work: 1170, due: 1200)))
        let fx = sch.tick(TickInput(mono: 1001, wall: now + 1))
        #expect(fx.contains(.showToast(.short, secondsLeft: 29)))
    }

    @Test func outsideHoursStoppedAndSafeModeRestoreAsSuch() {
        #expect(restored(.restore(snap("stopped"))).state == .stopped)
        #expect(restored(.restore(snap("safeMode"))).state == .safeMode)
        var office = GazeSettings(); office.officeHours.enabled = true
        let sunday = date("2026-12-13 10:00:00") // weekday 1, not an office day
        var sch = restored(.restore(snap("outsideOfficeHours")), settings: office, wall: sunday)
        #expect(sch.state == .outsideOfficeHours)
        _ = sch.tick(TickInput(mono: 1001, wall: sunday + 1))
        #expect(sch.state == .outsideOfficeHours)
    }

    @Test func onBreakSnapshotRestoresAsFreshInterval() {
        let s = snap("onBreak", info: .init(kind: .short, total: 20, remaining: 5, skip: .anytime, endEarlyAt: 16, snoozable: true))
        let sch = restored(.restore(s))
        #expect(sch.state == .working && sch.secondsUntilDue == 1200)
    }

    // MARK: - Pause deadlines

    @Test func timedPauseSnapshotsAsWallDeadline() {
        var h = Harness(settings: GazeSettings())
        h.advance(10)
        h.send(.pause(.minutes(15)))
        h.advance(60)
        #expect(h.scheduler.snapshot(wall: h.clock.wall).pausedUntil == h.clock.wall + 840)
        // Indefinitely: paused with no deadline.
        var h2 = Harness(settings: GazeSettings())
        h2.send(.pause(.indefinitely))
        let s = h2.scheduler.snapshot(wall: h2.clock.wall)
        #expect(s.stateTag == "paused" && s.pausedUntil == nil)
    }

    @Test func untilTomorrowSnapshotsItsWallDeadline() {
        var h = Harness(settings: GazeSettings())
        h.send(.pause(.untilTomorrow))
        #expect(h.scheduler.snapshot(wall: h.clock.wall).pausedUntil == date("2026-12-15 09:00:00"))
    }

    @Test func futurePauseIsRearmedAndExpires() {
        var sch = restored(.restore(snap("paused", paused: now + 120)))
        #expect(sch.state == .paused(until: now + 120))
        _ = sch.tick(TickInput(mono: 1119, wall: now + 119))
        #expect(sch.state == .paused(until: now + 120))
        _ = sch.tick(TickInput(mono: 1120, wall: now + 120))
        #expect(sch.state == .working)
    }

    @Test func pastPauseResumesWithFloor() {
        let sch = restored(.restore(snap("paused", work: 1199, due: 1200, paused: now - 5)))
        #expect(sch.state == .working && sch.secondsUntilDue == 15)
    }

    @Test func indefinitePauseRestoresPaused() {
        #expect(restored(.restore(snap("paused", paused: nil))).state == .paused(until: nil))
    }

    // MARK: - creditAway

    @Test func creditAwayShortAdvancesCycleAndResets() {
        var settings = GazeSettings(); settings.longBreak = 300; settings.longEvery = 3
        let sch = restored(.creditAway(snap(work: 900, cycle: 1), away: 60), settings: settings)
        #expect(sch.state == .working && sch.activeWorkSeconds == 0 && sch.secondsUntilDue == 1200)
        #expect(sch.cycleCount == 2 && sch.snoozesUsed == 0)
        #expect(sch.lastAway == AwayRecord(duration: 60, credited: .short, undoable: true))
    }

    @Test func creditAwayShortCapsCycleAtLongEvery() {
        var settings = GazeSettings(); settings.longBreak = 300; settings.longEvery = 3
        let sch = restored(.creditAway(snap(cycle: 3), away: 60), settings: settings)
        #expect(sch.cycleCount == 3 && sch.nextBreakKind == .long)
    }

    @Test func creditAwayLongResetsCycle() {
        var settings = GazeSettings(); settings.longBreak = 300; settings.longEvery = 3
        let sch = restored(.creditAway(snap(cycle: 2), away: 600), settings: settings)
        #expect(sch.cycleCount == 0 && sch.lastAway?.credited == .long)
    }

    @Test func creditAwayKeepsPauseAndStop() {
        #expect(restored(.creditAway(snap("paused", paused: nil), away: 3600)).state == .paused(until: nil))
        #expect(restored(.creditAway(snap("stopped"), away: 3600)).state == .stopped)
    }

    // MARK: - abandonBreak and safe mode

    @Test func abandonBreakStartsFreshInterval() {
        let sch = restored(.abandonBreak(snap("onBreak"), .taken))
        #expect(sch.state == .working && sch.secondsUntilDue == 1200)
    }

    private func breakInfo(_ kind: BreakKind, total: TimeInterval, remaining: TimeInterval) -> BreakInfo {
        BreakInfo(kind: kind, total: total, remaining: remaining, skip: .anytime, endEarlyAt: 0.8 * total, snoozable: false)
    }

    @Test func abandonedTakenBreakRecordsItAndEndsTheSession() {
        var s = snap("onBreak", info: breakInfo(.short, total: 20, remaining: 5)); s.sessionWork = 1200; s.sessionTarget = 1200
        let sch = restored(.abandonBreak(s, .taken))
        #expect(sch.launchEffects == [.record(.breakEnded(.short, .taken, 15)), .record(.sessionEnded(duration: 1200, target: 1200))])
        #expect(sch.ongoingSession.duration == 0)
    }

    @Test func abandonedSkippedBreakKeepsTheSession() {
        var s = snap("onBreak", info: breakInfo(.long, total: 300, remaining: 290)); s.sessionWork = 1500; s.sessionTarget = 1200
        let sch = restored(.abandonBreak(s, .skipped))
        #expect(sch.launchEffects == [.record(.breakEnded(.long, .skipped, 10))])
        #expect(sch.ongoingSession == Session(duration: 1500, target: 1200)) // a skip doesn't end a session (Decision 6)
    }

    @Test func abandonedPlannedBreakRecordsItsOutcome() throws {
        let id = UUID()
        var s = snap("onBreak", info: breakInfo(.planned, total: 600, remaining: 100)); s.sessionWork = 900; s.plannedOnBreak = id
        let back = try JSONDecoder().decode(SchedulerSnapshot.self, from: JSONEncoder().encode(s))
        #expect(back.plannedOnBreak == id)
        let sch = restored(.abandonBreak(back, .taken))
        #expect(sch.launchEffects == [.record(.breakEnded(.planned, .taken, 500)), .record(.planned(id, .taken)),
                                      .record(.sessionEnded(duration: 900, target: 1200))])
        var early = s; early.breakInfo = breakInfo(.planned, total: 600, remaining: 500); early.breakElapsed = 100
        #expect(restored(.abandonBreak(early, .skipped)).launchEffects == [.record(.breakEnded(.planned, .skipped, 100)), .record(.planned(id, .skipped))])
    }

    @Test func abandonedWarningRecordsNothing() {
        #expect(restored(.abandonBreak(snap("warning"), .skipped)).launchEffects.isEmpty)
    }

    @Test func safeModeSchedulerIsInert() {
        var sch = restored(.safeMode)
        #expect(sch.state == .safeMode)
        var fx: [Effect] = []
        for t in 1...5000 { fx += sch.tick(TickInput(mono: 1000 + TimeInterval(t), wall: now + TimeInterval(t))) }
        #expect(fx.isEmpty && sch.state == .safeMode && sch.activeWorkSeconds == 0)
        #expect(sch.handle(.startBreakNow, at: TickInput(mono: 6000, wall: now + 5000)).isEmpty)
        _ = sch.handle(.resume, at: TickInput(mono: 6000, wall: now + 5000))
        #expect(sch.state == .working && sch.secondsUntilDue == 1200)
        var sch2 = restored(.safeMode)
        _ = sch2.handle(.start, at: TickInput(mono: 1000, wall: now))
        #expect(sch2.state == .working)
    }

    // MARK: - Restore-tick call guard (Task 6 review)

    @Test func callAlreadyActiveAtLaunchDoesNotEndABreak() {
        var sch = restored(.restore(snap(work: 300)))
        let meeting = Activity(hardReasons: [.meeting(app: "Zoom")])
        _ = sch.handle(.startBreakNow, at: TickInput(mono: 1000, wall: now, activity: meeting))
        let fx = sch.tick(TickInput(mono: 1001, wall: now + 1, activity: meeting))
        #expect(!fx.contains { if case .endBreak = $0 { true } else { false } })
        guard case .onBreak = sch.state else { Issue.record("break ended"); return }
        // A call that starts later still ends it.
        let camera = Activity(hardReasons: [.meeting(app: "Zoom"), .camera(device: "FaceTime HD")])
        #expect(sch.tick(TickInput(mono: 1002, wall: now + 2, activity: camera)).contains(.endBreak(.endedByCall(taken: false))))
    }
}
