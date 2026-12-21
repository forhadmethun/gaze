import Foundation
import Testing
@testable import GazeCore

private let on = ReminderContext(counting: true, blocked: false)
private let off = ReminderContext(counting: false, blocked: false)
private let held = ReminderContext(counting: true, blocked: true)

private func settings(posture: Bool = false, blink: Bool = false, reset: Bool = true) -> ReminderSettings {
    var s = ReminderSettings()
    s.posture.enabled = posture; s.posture.interval = 600
    s.blink.enabled = blink; s.blink.interval = 600
    s.resetAfterBreak = reset
    return s
}

private func run(_ c: inout ReminderClock, _ n: Int, _ ctx: ReminderContext) -> [ReminderAppearance?] {
    (0..<n).map { _ in c.tick(delta: 1, context: ctx) }
}

@Test func blinkDueAfterIntervalOfPresentTime() {
    var c = ReminderClock(settings: settings(blink: true))
    #expect(run(&c, 599, on).allSatisfy { $0 == nil })
    #expect(c.tick(delta: 1, context: on) == ReminderAppearance(ids: [Reminder.blink.id], sound: nil))
}

@Test func notCountingDoesNotAdvance() {
    var c = ReminderClock(settings: settings(blink: true))
    #expect(run(&c, 300, on).allSatisfy { $0 == nil })
    #expect(run(&c, 600, off).allSatisfy { $0 == nil })
    #expect(run(&c, 299, on).allSatisfy { $0 == nil })
    #expect(c.tick(delta: 1, context: on)?.ids == [Reminder.blink.id])
}

@Test func dueTogetherCombineWithOneSound() {
    var c = ReminderClock(settings: settings(posture: true, blink: true))
    _ = run(&c, 599, on)
    #expect(c.tick(delta: 1, context: on) == ReminderAppearance(ids: [Reminder.posture.id, Reminder.blink.id], sound: .system("Pop")))
}

@Test func heldWhileBlockedThenShownOnce() {
    var c = ReminderClock(settings: settings(blink: true))
    _ = run(&c, 599, on)
    #expect(run(&c, 101, held).allSatisfy { $0 == nil })
    #expect(c.tick(delta: 1, context: on)?.ids == [Reminder.blink.id])
    #expect(c.tick(delta: 1, context: on) == nil)
}

@Test func heldReminderJoinsLaterOne() {
    var s = settings(posture: true, blink: true)
    s.blink.interval = 600; s.posture.interval = 630
    var c = ReminderClock(settings: s)
    #expect(run(&c, 650, held).allSatisfy { $0 == nil })
    #expect(c.tick(delta: 1, context: on)?.ids == [Reminder.posture.id, Reminder.blink.id])
}

@Test func resetAfterBreakOnlyWhenEnabled() {
    for (reset, expected) in [(false, 400.0), (true, 0.0)] {
        var c = ReminderClock(settings: settings(blink: true, reset: reset))
        _ = run(&c, 400, on)
        c.breakEnded()
        #expect(c.elapsed(Reminder.blink.id) == expected)
    }
}

@Test func shorterIntervalFiresNextTick() {
    var c = ReminderClock(settings: settings(blink: true))
    _ = run(&c, 500, on)
    var s = settings(blink: true); s.blink.interval = 300
    c.apply(s)
    #expect(c.elapsed(Reminder.blink.id) == 500)
    #expect(c.tick(delta: 1, context: on)?.ids == [Reminder.blink.id])
}

@Test func disabledNeverFires() {
    var c = ReminderClock(settings: settings())
    #expect(run(&c, 2000, on).allSatisfy { $0 == nil })
    #expect(c.elapsed(Reminder.blink.id) == 0)
}

@Test func disablingDropsPending() {
    var c = ReminderClock(settings: settings(blink: true))
    _ = run(&c, 700, held)
    c.apply(settings())
    #expect(c.tick(delta: 1, context: on) == nil)
}

@Test func dueWhileNotCountingStaysUndue() {
    var c = ReminderClock(settings: settings(blink: true))
    _ = run(&c, 599, on)
    #expect(c.tick(delta: 1, context: off) == nil)
    #expect(c.tick(delta: 1, context: on)?.ids == [Reminder.blink.id])
}

@Test func contextFromState() {
    #expect(ReminderContext.from(state: .working, away: false, hardReason: false) == ReminderContext(counting: true, blocked: false))
    #expect(ReminderContext.from(state: .working, away: true, hardReason: false).counting == false)
    #expect(ReminderContext.from(state: .stopped, away: false, hardReason: false).counting == false)
    #expect(ReminderContext.from(state: .paused(until: nil), away: false, hardReason: false).counting == false)
    #expect(ReminderContext.from(state: .holdingOff, away: false, hardReason: false) == ReminderContext(counting: true, blocked: true))
    #expect(ReminderContext.from(state: .countdown(3), away: false, hardReason: false).blocked)
    #expect(ReminderContext.from(state: .deferred([]), away: false, hardReason: true) == ReminderContext(counting: true, blocked: true))
    #expect(ReminderContext.from(state: .warning(secondsLeft: 5), away: false, hardReason: false).blocked == false)
}

@Test func combineShowsNearlyDueRemindersTogetherAndRestartsThem() {
    var s = settings(posture: true, blink: true); s.posture.interval = 630; s.combine = true
    var c = ReminderClock(settings: s)
    _ = run(&c, 599, on)
    // Blink is due; posture is 30 s away, inside the 60 s window, so it joins.
    #expect(c.tick(delta: 1, context: on)?.ids == [Reminder.posture.id, Reminder.blink.id])
    #expect(c.elapsed(Reminder.posture.id) == 0)
    #expect(run(&c, 599, on).allSatisfy { $0 == nil })
}

@Test func withoutCombineNearlyDueShowsOnItsOwn() {
    var s = settings(posture: true, blink: true); s.posture.interval = 630
    var c = ReminderClock(settings: s)
    _ = run(&c, 599, on)
    #expect(c.tick(delta: 1, context: on)?.ids == [Reminder.blink.id])
    #expect(run(&c, 29, on).allSatisfy { $0 == nil })
    #expect(c.tick(delta: 1, context: on)?.ids == [Reminder.posture.id])
}

@Test func combineWindowIsAMinuteOrAQuarterInterval() {
    #expect(ReminderClock.combineWindow(1800) == 60 && ReminderClock.combineWindow(120) == 30)
}
