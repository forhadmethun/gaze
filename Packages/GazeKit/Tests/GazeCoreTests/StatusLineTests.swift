import Foundation
import Testing
@testable import GazeCore

struct StatusLineTests {
    @Test func working() {
        #expect(StatusLine.text(state: .working, secondsUntilDue: 24 * 60 + 10, nextKind: .short, score: 82) == "Working · next break in 25 min · score 82")
    }
    @Test func noScoreAndRoundsUp() {
        #expect(StatusLine.text(state: .working, secondsUntilDue: 1, nextKind: .short, score: nil) == "Working · next break in 1 min · score —")
    }
    @Test func stoppedAndPausedAndBreak() {
        #expect(StatusLine.text(state: .stopped, secondsUntilDue: 0, nextKind: .short, score: nil) == "Stopped · next break in 0 min · score —")
        #expect(StatusLine.text(state: .paused(until: nil), secondsUntilDue: 600, nextKind: .short, score: 70) == "Paused · next break in 10 min · score 70")
        #expect(StatusLine.text(state: .deferred([.focus]), secondsUntilDue: 0, nextKind: .short, score: nil).hasPrefix("Focus · "))
    }
}
