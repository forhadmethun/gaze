import Foundation
import Testing
@testable import GazeCore

private func startsBreak(_ effects: [Effect]) -> Bool {
    effects.contains { if case .startBreak = $0 { true } else { false } }
}

private func deferredRecords(_ effects: [Effect]) -> [Effect] {
    effects.filter { if case .record(.deferred) = $0 { true } else { false } }
}

private func nudges(_ effects: [Effect]) -> [Effect] {
    effects.filter { if case .overtimeNudge = $0 { true } else { false } }
}

private let zoom = Activity(hardReasons: [.meeting(app: "zoom.us")])
private let video = Activity(softReasons: [.video(app: "Safari")])
private let videoAndZoom = Activity(hardReasons: [.meeting(app: "zoom.us")], softReasons: [.video(app: "Safari")])

/// Balanced preset, video from 1 s before the warning until the soft cap expires into a 15 s warning.
private func exhaustedSoft() -> Harness {
    var h = Harness(settings: .preset(.balanced)); h.advance(1139)
    h.advance(1801, video)
    return h
}

struct SchedulerSmartPauseTests {
    @Test func hardReasonDefersUntilClearThenCooldownThenWarning() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1100)
        #expect(h.advance(100, zoom).allSatisfy { if case .startBreak = $0 { false } else { true } })
        #expect(h.scheduler.state == .deferred([.meeting(app: "zoom.us")]))
        h.advance(600, zoom); h.advance(119)
        #expect(h.advance(1).contains(.showToast(.short, secondsLeft: 15)))
    }

    @Test func deferralHidesWhatIsShowing() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1140)
        #expect(h.scheduler.state == .warning(secondsLeft: 60))
        #expect(h.advance(1, zoom).contains(.hideToast))
        var h2 = Harness(settings: .preset(.balanced)); h2.advance(1197)
        let e = h2.advance(1, zoom)
        #expect(e.contains(.hideCountdown)); #expect(e.contains(.hideToast))
    }

    @Test func reasonDuringCooldownReDefers() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1139)
        h.advance(10, zoom); h.advance(100)
        h.advance(1, zoom)
        #expect(h.scheduler.state == .deferred([.meeting(app: "zoom.us")]))
        h.advance(119)
        #expect(h.advance(1).contains(.showToast(.short, secondsLeft: 15)))
    }

    @Test func overlappingReasonsRecordedOnce() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1139)
        let meeting = zoom
        var e = h.advance(100, video) // video 0–100
        e += h.advance(200, videoAndZoom) // video 100–300 plus meeting 100–300
        e += h.advance(100, meeting) // meeting 300–400
        e += h.advance(120) // cooldown
        #expect(deferredRecords(e) == [.record(.deferred(400))])
        #expect(e.contains(.showToast(.short, secondsLeft: 15)))
    }

    @Test func softCapExpiresWithoutCooldownAndIgnoresSoft() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1200 - 61)
        h.advance(1800, video)
        #expect(h.advance(1, video).contains(.showToast(.short, secondsLeft: 15)))
        #expect(h.advance(15, video).contains { if case .startBreak = $0 { true } else { false } })
    }

    @Test func softClockPausedDuringHardReason() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1139)
        h.advance(1001, video) // the deferral starts on the first tick, then 1000 s of video
        h.advance(1000, videoAndZoom)
        h.advance(799, video)
        #expect(h.scheduler.state == .deferred([.video(app: "Safari")]))
        #expect(h.advance(1, video).contains(.showToast(.short, secondsLeft: 15)))
    }

    @Test func hardAfterExhaustionStillDefersThenCooldown() {
        var h = exhaustedSoft()
        #expect(h.scheduler.state == .warning(secondsLeft: 15))
        #expect(h.advance(300, zoom).contains(.hideToast))
        #expect(h.scheduler.state == .deferred([.meeting(app: "zoom.us")]))
        #expect(!h.advance(119, video).contains { if case .showToast = $0 { true } else { false } }) // soft is still ignored
        #expect(h.advance(1, video).contains(.showToast(.short, secondsLeft: 15)))
    }

    @Test func snoozeResetsSoftExhaustion() {
        var h = exhaustedSoft()
        #expect(h.send(.snooze(300)).contains(.hideToast))
        #expect(!startsBreak(h.advance(300, video)))
        #expect(h.scheduler.state == .deferred([.video(app: "Safari")]))
    }

    @Test func snoozeAndPauseWorkFromDeferredAndRecordIt() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1139)
        h.advance(51, zoom)
        let e = h.send(.snooze(300))
        #expect(deferredRecords(e) == [.record(.deferred(50))])
        #expect(h.scheduler.secondsUntilDue == 310) // snoozed from the original due (1500), not from now
        h.advance(250, zoom) // deferred again at the snoozed warning
        #expect(h.scheduler.state == .deferred([.meeting(app: "zoom.us")]))
        h.send(.pause(.minutes(15)))
        #expect(h.scheduler.state.phase == "paused")
    }

    @Test func callDuringBreakEnds() {
        var h = Harness(settings: .preset(.wellness)); h.advance(1500); h.advance(25)
        #expect(h.advance(1, Activity(hardReasons: [.camera(device: "FaceTime HD")])).contains(.endBreak(.endedByCall(taken: true))))
        var h2 = Harness(settings: .preset(.wellness)); h2.advance(1500); h2.advance(10)
        #expect(h2.advance(1, Activity(hardReasons: [.presenting])).contains(.endBreak(.endedByCall(taken: false))))
    }

    @Test func callAlreadyOnAtBreakStartDoesNotEndIt() {
        var h = Harness(settings: .preset(.wellness)); h.advance(600, zoom)
        h.send(.startBreakNow)
        #expect(!h.advance(10, zoom).contains { if case .endBreak = $0 { true } else { false } })
    }

    @Test func holdOffDelaysUpToCap() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1199)
        let typing = Activity(holdOff: true)
        #expect(h.advance(1, typing).contains(.showHoldOff))
        #expect(h.advance(59, typing).allSatisfy { if case .startBreak = $0 { false } else { true } })
        #expect(h.advance(1, typing).contains { if case .startBreak = $0 { true } else { false } })
    }

    @Test func holdOffClearsEarly() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1199)
        let e = h.advance(3, Activity(holdOff: true))
        #expect(e.filter { $0 == .showHoldOff }.count == 1); #expect(!startsBreak(e))
        #expect(h.scheduler.state == .holdingOff)
        let started = h.advance(1)
        #expect(startsBreak(started)); #expect(started.contains(.hideCountdown))
    }

    @Test func reasonDuringHoldOffDefers() {
        var h = Harness(settings: .preset(.balanced)); h.advance(1199)
        h.advance(2, Activity(holdOff: true))
        #expect(h.advance(1, Activity(hardReasons: [.meeting(app: "zoom.us")], holdOff: true)).contains(.hideCountdown))
        #expect(h.scheduler.state == .deferred([.meeting(app: "zoom.us")]))
    }

    @Test func overtimeNudgeOnlyWithoutHardReason() {
        var s = GazeSettings.preset(.balanced); s.maxSoftDeferral = nil
        var h = Harness(settings: s); h.advance(1200 - 61)
        let e = h.advance(661, Activity(softReasons: [.deepFocus(app: "Xcode")]))
        #expect(e.contains(.overtimeNudge(minutes: 10)))
        #expect(nudges(e).count == 1)
        #expect(nudges(h.advance(599, Activity(softReasons: [.deepFocus(app: "Xcode")]))).isEmpty)
        #expect(nudges(h.advance(1, Activity(softReasons: [.deepFocus(app: "Xcode")]))) == [.overtimeNudge(minutes: 20)])
        var h2 = Harness(settings: .preset(.balanced)); h2.advance(1139)
        #expect(!h2.advance(1300, Activity(hardReasons: [.meeting(app: "zoom.us")])).contains { if case .overtimeNudge = $0 { true } else { false } })
    }
}
