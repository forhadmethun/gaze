import Foundation
import Testing
@testable import GazeCore

private let weekdays9to5 = OfficeHours(enabled: true, days: [2, 3, 4, 5, 6], start: .init(hour: 9), end: .init(hour: 17))

private func settings(_ hours: OfficeHours) -> GazeSettings {
    var s = GazeSettings.preset(.balanced); s.officeHours = hours; return s
}

private func startsBreak(_ effects: [Effect]) -> Bool {
    effects.contains { if case .startBreak = $0 { true } else { false } }
}

@Test func outsideHoursStopsCountingAndResetsAtStart() {
    var h = Harness(settings: settings(weekdays9to5), wall: date("2026-12-14 16:59:00"))
    h.advance(120); #expect(h.scheduler.state == .outsideOfficeHours)
    let w = h.scheduler.activeWorkSeconds; h.advance(3600); #expect(h.scheduler.activeWorkSeconds == w)
    h.scheduler.cycleCount = 3
    h.setWall(date("2026-12-15 09:00:00")); h.advance(1)
    #expect(h.scheduler.state == .working && h.scheduler.activeWorkSeconds <= 1)
    #expect(h.scheduler.cycleCount == 0)
    #expect(h.scheduler.secondsUntilDue >= 1139)
}

@Test func enteringHoursPersists() {
    var h = Harness(settings: settings(weekdays9to5), wall: date("2026-12-14 08:00:00"))
    h.advance(1); #expect(h.scheduler.state == .outsideOfficeHours)
    h.setWall(date("2026-12-14 09:00:00"))
    #expect(h.advance(1).contains(.persist))
}

@Test func weekendIsOutsideHours() {
    var h = Harness(settings: settings(weekdays9to5), wall: date("2026-12-19 12:00:00"))
    h.advance(1); #expect(h.scheduler.state == .outsideOfficeHours)
}

@Test func leavingHoursDismissesWarningAndSkipsDueBreak() {
    var h = Harness(settings: settings(weekdays9to5), wall: date("2026-12-14 16:59:30"))
    h.advance(1); h.scheduler.dueAtWork = h.scheduler.activeWork + 45
    h.advance(1); #expect(h.scheduler.state == .warning(secondsLeft: 44))
    let fx = h.advance(28)
    #expect(h.scheduler.state == .outsideOfficeHours)
    #expect(fx.contains(.hideToast) && !startsBreak(fx))
}

@Test func breakInProgressFinishesThenGoesOutside() {
    var h = Harness(settings: settings(weekdays9to5), wall: date("2026-12-14 16:59:30"))
    h.advance(1); h.send(.customBreak(120, .ui))
    h.advance(40) // wall passes 17:00 mid break
    guard case .onBreak = h.scheduler.state else { Issue.record("break ended early"); return }
    h.advance(90)
    #expect(h.scheduler.state == .outsideOfficeHours)
}

@Test func awayAndSmartPauseIgnoredOutsideHours() {
    var h = Harness(settings: settings(weekdays9to5), wall: date("2026-12-14 18:00:00"))
    h.advance(1)
    h.advance(1, Activity(idleSeconds: 900, hardReasons: [.meeting(app: "zoom.us")]))
    #expect(h.scheduler.state == .outsideOfficeHours)
    #expect(h.scheduler.lastAway == nil)
}

@Test func pausedAndStoppedBeatOfficeHours() {
    var h = Harness(settings: settings(weekdays9to5), wall: date("2026-12-14 10:00:00"))
    h.send(.pause(.indefinitely)); h.setWall(date("2026-12-14 20:00:00")); h.advance(1)
    #expect(h.scheduler.state == .paused(until: nil))
    h.send(.stop); h.advance(1)
    #expect(h.scheduler.state == .stopped)
    h.setWall(date("2026-12-14 21:00:00")); h.send(.start); h.advance(1)
    #expect(h.scheduler.state == .outsideOfficeHours) // start works, then hours apply
}

@Test func untilTomorrowUsesNextOfficeStartOrFallback() {
    var s = GazeSettings(); s.officeHours = weekdays9to5
    #expect(pauseUntilTomorrow(now: date("2026-12-18 16:00:00"), settings: s, calendar: berlin) == date("2026-12-21 09:00:00"))
    #expect(pauseUntilTomorrow(now: date("2026-12-14 08:00:00"), settings: s, calendar: berlin) == date("2026-12-14 09:00:00"))
    #expect(pauseUntilTomorrow(now: date("2026-12-14 00:30:00"), settings: s, calendar: berlin) == date("2026-12-14 09:00:00"))
    #expect(pauseUntilTomorrow(now: date("2026-12-19 08:00:00"), settings: s, calendar: berlin) == date("2026-12-21 09:00:00")) // Saturday
    s.officeHours.enabled = false
    #expect(pauseUntilTomorrow(now: date("2026-12-18 16:00:00"), settings: s, calendar: berlin) == date("2026-12-19 09:00:00"))
    #expect(pauseUntilTomorrow(now: date("2026-12-18 00:30:00"), settings: s, calendar: berlin) == date("2026-12-18 09:00:00"))
    s.tomorrowFallbackHour = 7
    #expect(pauseUntilTomorrow(now: date("2026-12-18 16:00:00"), settings: s, calendar: berlin) == date("2026-12-19 07:00:00"))
}

@Test func untilTomorrowPauseExpiresOnWallClock() {
    var h = Harness(settings: .preset(.balanced), wall: date("2026-12-14 16:00:00"))
    h.send(.pause(.untilTomorrow))
    #expect(h.scheduler.state == .paused(until: date("2026-12-15 09:00:00")))
    h.advance(10); #expect(h.scheduler.state == .paused(until: date("2026-12-15 09:00:00")))
    h.setWall(date("2026-12-15 09:00:00")); h.advance(1)
    #expect(h.scheduler.state == .working)
}

@Test func timedPauseAutoResumes() {
    var h = Harness(settings: .preset(.balanced))
    h.send(.pause(.minutes(15)))
    h.advance(899); #expect(h.scheduler.state != .working)
    guard case .paused = h.scheduler.state else { Issue.record("not paused"); return }
    h.advance(1); #expect(h.scheduler.state == .working)
}

@Test func nextOfficeStartEdgeCases() {
    #expect(nextOfficeStart(after: date("2026-12-14 08:00:00"), hours: weekdays9to5, calendar: berlin) == date("2026-12-14 09:00:00"))
    #expect(nextOfficeStart(after: date("2026-12-14 09:00:00"), hours: weekdays9to5, calendar: berlin) == date("2026-12-15 09:00:00"))
    var off = weekdays9to5; off.enabled = false
    #expect(nextOfficeStart(after: date("2026-12-14 08:00:00"), hours: off, calendar: berlin) == nil)
    var none = weekdays9to5; none.days = []
    #expect(nextOfficeStart(after: date("2026-12-14 08:00:00"), hours: none, calendar: berlin) == nil)
}

@Test func dstDayOfficeHoursStillNine() {
    // Clocks go forward on Sun 2026-03-29.
    #expect(nextOfficeStart(after: date("2026-03-28 18:00:00"), hours: weekdays9to5, calendar: berlin) == date("2026-03-30 09:00:00"))
    #expect(nextOfficeStart(after: date("2026-03-27 18:00:00"), hours: weekdays9to5, calendar: berlin) == date("2026-03-30 09:00:00"))
}

@Test func officeHoursCrossingMidnightBelongToStartDay() {
    let night = OfficeHours(enabled: true, days: [2, 3, 4, 5, 6], start: .init(hour: 22), end: .init(hour: 2))
    var h = Harness(settings: settings(night), wall: date("2026-12-18 23:00:00")) // Friday
    h.advance(1); #expect(h.scheduler.state == .working)
    h.setWall(date("2026-12-19 01:00:00")); h.advance(1); #expect(h.scheduler.state == .working) // Sat, Friday's window
    h.setWall(date("2026-12-19 02:00:00")); h.advance(1); #expect(h.scheduler.state == .outsideOfficeHours)
    h.setWall(date("2026-12-19 23:00:00")); h.advance(1); #expect(h.scheduler.state == .outsideOfficeHours) // Sat starts nothing
    h.setWall(date("2026-12-21 01:00:00")); h.advance(1); #expect(h.scheduler.state == .outsideOfficeHours) // Sun starts nothing
    #expect(nextOfficeStart(after: date("2026-12-18 23:00:00"), hours: night, calendar: berlin) == date("2026-12-21 22:00:00"))
}

@Test func wallClockJumpDoesNotMoveCountdown() { // Review Focus 4
    var h = Harness(settings: .preset(.balanced)); h.advance(600)
    h.setWall(h.clock.wall.addingTimeInterval(7200)); h.advance(1); #expect(h.scheduler.secondsUntilDue == 599)
    h.setWall(h.clock.wall.addingTimeInterval(-86400)); h.advance(1); #expect(h.scheduler.secondsUntilDue == 598)
}

@Test func lockAcrossOfficeStartCreditsOnlyInHoursAway() {
    var h = Harness(settings: settings(weekdays9to5), wall: date("2026-12-14 18:00:00"))
    h.advance(1, Activity(events: [.init(kind: .lock, mono: h.mono)])) // locked overnight, outside hours
    h.jump(53998, idle: 0) // Tuesday 08:59:59, still locked
    h.advance(1) // 09:00:00: hours start
    h.advance(599)
    let e = h.advance(1, Activity(events: [.init(kind: .unlock, mono: h.mono)])) // 09:10:00, stamped 09:09:59
    #expect(e.contains(.record(.naturalBreak(.short, 599)))) // the in-hours part, not 15 h
}

@Test func lockAcrossOfficeStartIgnoresOvernightIdle() { // macOS keeps counting HID idle while locked
    var h = Harness(settings: settings(weekdays9to5), wall: date("2026-12-14 18:00:00"))
    h.advance(1, Activity(events: [.init(kind: .lock, mono: h.mono)]))
    h.jump(53998, idle: 53998) // Tuesday 08:59:59
    h.advance(1, Activity(idleSeconds: 54000)) // 09:00:00: hours start
    for i in 1...599 { h.advance(1, Activity(idleSeconds: 54000 + TimeInterval(i))) }
    let e = h.advance(1, Activity(events: [.init(kind: .unlock, mono: h.mono)])) // 09:10:00, stamped 09:09:59
    #expect(e.contains(.record(.naturalBreak(.short, 599)))) // idle can't backdate the away before the office start
}

// MARK: - Final review: sessions end with office hours

@Test func leavingHoursEndsTheSession() {
    var s = settings(weekdays9to5); s.workInterval = 3000
    var h = Harness(settings: s, wall: date("2026-12-14 16:30:00"))
    let evening = h.advance(1800) // through 17:00:00
    #expect(h.scheduler.state == .outsideOfficeHours)
    let ended = evening.filter { if case .record(.sessionEnded) = $0 { true } else { false } }
    #expect(ended == [.record(.sessionEnded(duration: 1800, target: 3000))])
    h.setWall(date("2026-12-15 08:50:00")); h.advance(600) // back before the start, into hours at 09:00
    #expect(h.scheduler.state == .working)
    let morning = h.advance(3100) // the first break is due at 09:50 and taken
    let next = morning.filter { if case .record(.sessionEnded) = $0 { true } else { false } }
    #expect(next.count == 1)
    if case .record(.sessionEnded(let d, let t)) = next.first { #expect(d <= 3000 && t == 3000) }
}
