import Foundation

/// Seconds a reminder clock may advance for a tick `gap` seconds after the last. A bigger gap is a sleep or stall:
/// away accounting owns it, so reminders count nothing (the monotonic clock keeps running through sleep).
public func reminderDelta(gap: TimeInterval) -> TimeInterval {
    gap > Scheduler.maxTickGap ? 0 : max(0, gap)
}

/// What the reminder panel shows: cards, sticky cards folded aside, and appearances that arrived during a break.
public struct ReminderStack: Sendable, Equatable {
    public private(set) var cards: [Reminder] = []
    public private(set) var folded: [Reminder] = []
    public private(set) var queued: [Reminder] = []
    public private(set) var breakShowing = false
    public init() {}

    public var isEmpty: Bool { cards.isEmpty && folded.isEmpty }

    /// False when a break is showing: the appearance is queued, never lost.
    public mutating func show(_ new: [Reminder]) -> Bool {
        guard !new.isEmpty else { return false }
        guard !breakShowing else {
            queued += new.filter { n in !queued.contains { $0.id == n.id } }
            return false
        }
        for c in cards where c.stayUntilTicked && !new.contains(where: { $0.id == c.id }) && !folded.contains(where: { $0.id == c.id }) {
            folded.append(c)
        }
        folded.removeAll { f in new.contains { $0.id == f.id } }
        cards = new
        return true
    }

    /// True when ending the break released queued reminders onto the screen.
    @discardableResult public mutating func setBreakShowing(_ on: Bool) -> Bool {
        breakShowing = on
        if on { expireNonSticky(); return false }
        let q = queued
        queued = []
        return show(q)
    }

    public mutating func dismiss(_ id: UUID) { cards.removeAll { $0.id == id }; folded.removeAll { $0.id == id } }

    public mutating func expand(_ id: UUID) {
        guard let r = folded.first(where: { $0.id == id }) else { return }
        folded.removeAll { $0.id == id }
        cards.append(r)
    }

    public mutating func expireNonSticky() { cards.removeAll { !$0.stayUntilTicked } }
}
