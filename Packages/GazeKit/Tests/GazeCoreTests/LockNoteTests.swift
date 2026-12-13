@testable import GazeCore
import Testing

struct LockNoteTests {
    static let text = "Break finished while you were away"

    @Test func noteAfterBreakCompletedWhileLocked() {
        var n = LockNote()
        n.screenLocked(); n.breakEnded(.taken)
        #expect(n.screenUnlocked() == Self.text)
        #expect(n.screenUnlocked() == nil)
    }

    @Test func noNoteForSkippedOrUnlockedBreaks() {
        for outcome in [BreakOutcome.skipped, .emergency, .endedEarly, .snoozed, .endedByCall(taken: true)] {
            var n = LockNote()
            n.screenLocked(); n.breakEnded(outcome)
            #expect(n.screenUnlocked() == nil)
        }
        var n = LockNote()
        n.breakEnded(.taken); n.screenLocked()
        #expect(n.screenUnlocked() == nil)
    }

    @Test func lockAfterBreakStartedStillCounts() {
        // lock-on-break: the break starts, the Mac locks a moment later, the break completes, the user unlocks.
        var n = LockNote()
        n.screenLocked(); n.screenLocked() // duplicate lock events are harmless
        n.breakEnded(.taken)
        #expect(n.screenUnlocked() == Self.text)
    }

    @Test func staleFlagDoesNotLeakIntoNextLock() {
        var n = LockNote()
        n.screenLocked(); n.breakEnded(.taken); _ = n.screenUnlocked()
        n.screenLocked()
        #expect(n.screenUnlocked() == nil)
    }
}

struct LockNoteStateTests {
    @Test func finishedWhileLockedIsTakenOnly() {
        var n = LockNote()
        n.screenLocked(); n.breakEnded(.skipped)
        #expect(n.isLocked && !n.finishedWhileLocked)
        n.breakEnded(.taken)
        #expect(n.finishedWhileLocked)
    }
}
