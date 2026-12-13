import GazeCore
import Testing
@testable import GazeSignals

@MainActor struct FocusFilterSignalTests {
    @Test func contributesFocusOnlyWhilePausing() {
        let signal = FocusFilterSignal()
        var a = Activity()
        signal.contribute(to: &a)
        #expect(a.softReasons.isEmpty)
        signal.pauses = true
        signal.contribute(to: &a)
        #expect(a.softReasons == [.focus])
    }

    @Test func decisions() {
        #expect(FocusDecision.make(pauses: true, stops: false, stoppedByFocus: false) == .init(command: nil, stoppedByFocus: false))
        #expect(FocusDecision.make(pauses: false, stops: true, stoppedByFocus: false) == .init(command: .stop, stoppedByFocus: true))
        // Focus ended: restart only what the Focus stopped.
        #expect(FocusDecision.make(pauses: false, stops: false, stoppedByFocus: true) == .init(command: .start, stoppedByFocus: false))
        #expect(FocusDecision.make(pauses: false, stops: false, stoppedByFocus: false) == .init(command: nil, stoppedByFocus: false))
    }
}
