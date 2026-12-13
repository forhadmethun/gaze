import Foundation
import Testing
@testable import GazeCore

struct ReminderStackTests {
    private let a = Reminder(title: "A", symbol: "eye", stayUntilTicked: true)
    private let b = Reminder(title: "B", symbol: "eye")
    private let c = Reminder(title: "C", symbol: "eye")

    @Test func gapsOverMaxTickGapCountAsNothing() {
        #expect(reminderDelta(gap: 1) == 1)
        #expect(reminderDelta(gap: Scheduler.maxTickGap) == Scheduler.maxTickGap)
        #expect(reminderDelta(gap: Scheduler.maxTickGap + 0.1) == 0)
        #expect(reminderDelta(gap: 3600) == 0)
        #expect(reminderDelta(gap: -2) == 0)
    }

    @Test func appearanceDuringBreakIsQueuedAndShownWhenItEnds() {
        var s = ReminderStack()
        _ = s.setBreakShowing(true)
        let r8638 = s.show([a, b])
        #expect(!r8638)
        #expect(s.cards.isEmpty)
        let r3002 = s.setBreakShowing(false)
        #expect(r3002)
        #expect(s.cards.map(\.id) == [a.id, b.id])
        #expect(s.queued.isEmpty)
    }

    @Test func breakEndWithNothingQueuedShowsNothing() {
        var s = ReminderStack()
        _ = s.setBreakShowing(true)
        let r5694 = s.setBreakShowing(false)
        #expect(!r5694)
    }

    @Test func newAppearanceFoldsStickyCards() {
        var s = ReminderStack()
        let r2359 = s.show([a, b])
        #expect(r2359)
        let r3844 = s.show([c])
        #expect(r3844)
        #expect(s.folded.map(\.id) == [a.id])
        #expect(s.cards.map(\.id) == [c.id])
        s.expand(a.id)
        #expect(s.folded.isEmpty && s.cards.map(\.id) == [c.id, a.id])
        s.dismiss(a.id)
        s.expireNonSticky()
        #expect(s.isEmpty)
    }

    @Test func breakStartDropsNonStickyCardsOnly() {
        var s = ReminderStack()
        _ = s.show([a, b])
        _ = s.setBreakShowing(true)
        #expect(s.cards.map(\.id) == [a.id])
    }
}
