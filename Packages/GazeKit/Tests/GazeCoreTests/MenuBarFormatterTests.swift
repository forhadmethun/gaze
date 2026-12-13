import Foundation
import Testing
@testable import GazeCore

private func title(_ state: SchedulerState = .working, due: TimeInterval = 0, since: TimeInterval = 0, kind: BreakKind = .short,
                   mode: MenuBarMode = .untilBreak, style: MenuBarStyle = .text, now: Date = .now) -> String? {
    MenuBarFormatter.title(state: state, secondsUntilDue: due, secondsSinceBreak: since, nextKind: kind, mode: mode, style: style, now: now)
}

struct MenuBarFormatterTests {
    @Test func formats() {
        #expect(MenuBarFormatter.title(state: .working, secondsUntilDue: 599, secondsSinceBreak: 0, nextKind: .short, mode: .untilBreak, style: .text) == "9:59")
        #expect(MenuBarFormatter.title(state: .working, secondsUntilDue: 754, secondsSinceBreak: 0, nextKind: .short, mode: .untilBreak, style: .text) == "12m")
        #expect(MenuBarFormatter.title(state: .working, secondsUntilDue: 3900, secondsSinceBreak: 0, nextKind: .long, mode: .untilBreak, style: .text) == "Long 1h 05m")
        #expect(MenuBarFormatter.title(state: .deferred([.meeting(app: "zoom.us")]), secondsUntilDue: 0, secondsSinceBreak: 0, nextKind: .short, mode: .untilBreak, style: .text) == "Meeting · zoom.us")
        #expect(MenuBarFormatter.title(state: .stopped, secondsUntilDue: 0, secondsSinceBreak: 0, nextKind: .short, mode: .untilBreak, style: .iconAndText) == nil)
        #expect(MenuBarFormatter.title(state: .working, secondsUntilDue: 100, secondsSinceBreak: 2520, nextKind: .short, mode: .sinceLastBreak, style: .text) == "42m")
        #expect(MenuBarFormatter.title(state: .working, secondsUntilDue: -3, secondsSinceBreak: 0, nextKind: .short, mode: .untilBreak, style: .text) == "0:00")
    }

    @Test func boundaries() {
        #expect(title(due: 600) == "10m")
        #expect(title(due: 3599) == "59m")
        #expect(title(due: 3600) == "1h 00m")
        #expect(title(due: 7260) == "2h 01m")
        #expect(title(due: 59.4) == "1:00") // rounds up, like the scheduler's countdown
        #expect(title(.warning(secondsLeft: 42), due: 42, kind: .long) == "Long 0:42")
    }

    @Test func pausedShowsDeadlineOrPlain() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        #expect(title(.paused(until: now.addingTimeInterval(14 * 60)), now: now) == "Paused 14m")
        #expect(title(.paused(until: now.addingTimeInterval(899.5)), now: now) == "Paused 15m")
        #expect(title(.paused(until: now.addingTimeInterval(3900)), now: now) == "Paused 1h 05m")
        #expect(title(.paused(until: now.addingTimeInterval(-5)), now: now) == "Paused 0m")
        #expect(title(.paused(until: nil), now: now) == "Paused")
    }

    @Test func iconOnlyStates() {
        #expect(title(.outsideOfficeHours, due: 500) == nil)
        #expect(title(.stopped, due: 500) == nil)
    }

    @Test func safeModeShowsTextExceptIconStyle() {
        for style in [MenuBarStyle.text, .iconAndText, .progressRing] { #expect(title(.safeMode, due: 500, style: style) == "Safe mode") }
        #expect(title(.safeMode, due: 500, style: .icon) == nil)
    }

    @Test func iconStyleIsAlwaysNil() {
        #expect(title(due: 500, style: .icon) == nil)
        #expect(title(.paused(until: nil), style: .icon) == nil)
        #expect(title(.deferred([.presenting]), style: .icon) == nil)
        #expect(title(due: 500, style: .progressRing) == "8:20")
    }

    @Test func deferredShowsFirstReasonLabel() {
        #expect(title(.deferred([.presenting])) == "Presenting")
    }

    @Test func newReasonLabels() {
        #expect(title(.deferred([.calendar(title: nil)])) == "Calendar")
        #expect(title(.deferred([.calendar(title: "Standup")])) == "Calendar · Standup")
        #expect(title(.deferred([.sharing(app: "OBS")])) == "Sharing · OBS")
        #expect(title(.deferred([.sharing(app: nil)])) == "Sharing")
        #expect(title(.deferred([.planned(name: "Lunch")])) == "Planned · Lunch")
    }

    @Test func progressIsElapsedFraction() {
        #expect(MenuBarFormatter.progress(secondsUntilDue: 1200, interval: 1200) == 0)
        #expect(MenuBarFormatter.progress(secondsUntilDue: 300, interval: 1200) == 0.75)
        #expect(MenuBarFormatter.progress(secondsUntilDue: 0, interval: 1200) == 1)
        #expect(MenuBarFormatter.progress(secondsUntilDue: 2000, interval: 1200) == 0) // snoozed past the interval
        #expect(MenuBarFormatter.progress(secondsUntilDue: 10, interval: 0) == 1)
    }

    @Test func unclampedApplyAllowsDebugShortTimers() {
        var h = Harness(settings: .preset(.balanced))
        var s = GazeSettings.preset(.balanced)
        s.workInterval = 30; s.shortBreak = 10
        h.scheduler.apply(settings: s, at: h.input, unclamped: true)
        #expect(h.scheduler.secondsUntilDue == 30)
        h.scheduler.apply(settings: s, at: h.input)
        #expect(h.scheduler.secondsUntilDue == 60) // the normal path still clamps
    }
}
