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

    private func d(_ mode: FocusDecision.Mode, flag: Bool, stopped: Bool) -> FocusDecision {
        FocusDecision.make(mode: mode, stoppedByFocus: flag, isStopped: stopped)
    }

    @Test func decisionTable() {
        typealias D = FocusDecision
        // stop
        #expect(d(.stop, flag: false, stopped: false) == D(command: .stop, stoppedByFocus: true, pauses: false))
        #expect(d(.stop, flag: false, stopped: true) == D(command: nil, stoppedByFocus: false, pauses: false)) // the user's own stop
        #expect(d(.stop, flag: true, stopped: true) == D(command: nil, stoppedByFocus: true, pauses: false)) // Focus A then Focus B
        #expect(d(.stop, flag: true, stopped: false) == D(command: .stop, stoppedByFocus: true, pauses: false))
        // pause
        #expect(d(.pause, flag: false, stopped: false) == D(command: nil, stoppedByFocus: false, pauses: true))
        #expect(d(.pause, flag: true, stopped: true) == D(command: nil, stoppedByFocus: true, pauses: true))
        // noChange = the Focus ended
        #expect(d(.noChange, flag: true, stopped: true) == D(command: .start, stoppedByFocus: false, pauses: false))
        #expect(d(.noChange, flag: true, stopped: false) == D(command: nil, stoppedByFocus: false, pauses: false))
        #expect(d(.noChange, flag: false, stopped: true) == D(command: nil, stoppedByFocus: false, pauses: false))
        #expect(d(.noChange, flag: false, stopped: false) == D(command: nil, stoppedByFocus: false, pauses: false))
    }
}
