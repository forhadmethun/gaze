import Testing
import GazeCore
@testable import GazeSignals

@MainActor struct AwayEventSignalTests {
    @Test func contributeDrainsEventsOnce() {
        let s = AwayEventSignal()
        s.record(.lock); s.record(.unlock)
        var a = Activity()
        s.contribute(to: &a)
        #expect(a.events.map(\.kind) == [.lock, .unlock])
        #expect(a.events[0].mono <= a.events[1].mono)
        var b = Activity()
        s.contribute(to: &b)
        #expect(b.events.isEmpty)
    }

    @Test func startStopIsIdempotent() {
        let s = AwayEventSignal()
        s.start(); s.start(); s.stop(); s.stop()
    }

    @Test func monoClockIsMonotonicNonNegative() {
        let a = MonoClock.now(), b = MonoClock.now()
        #expect(a >= 0 && b >= a)
    }
}
