import Foundation
import Testing
@testable import GazeCore

private func day(sessions: [Session] = [], taken: Int = 0, skipped: Int = 0, active: TimeInterval = 7200) -> DayStats {
    var d = DayStats()
    d.sessions = sessions; d.taken = taken; d.skipped = skipped; d.activeWork = active
    return d
}

struct ScreenScoreTests {
    @Test func perfectDay() {
        #expect(screenScore(day(sessions: [Session(duration: 1200, target: 1200), Session(duration: 1200, target: 1200)], taken: 2), ongoing: nil) == 100)
    }
    @Test func longSessionsTankDiscipline() {
        #expect(screenScore(day(sessions: [Session(duration: 3600, target: 1200)], taken: 1, skipped: 1), ongoing: nil) == 20)
    }
    @Test func medianOverTarget() {
        let s = Session(duration: 1500, target: 1200)
        #expect(screenScore(day(sessions: [s, s], taken: 3, skipped: 1), ongoing: nil) == 75)
    }
    @Test func weightedTarget() {
        let d = day(sessions: [Session(duration: 1200, target: 1200), Session(duration: 2400, target: 2700)], taken: 2)
        #expect(screenScore(d, ongoing: nil) == 100)
    }
    @Test func evenMedianIsMeanOfMiddle() {
        // durations 1000,1200,1800,5000 @1200: median 1500 -> factor .75; longest 5000 -> 1-(5000-1800)/2400 < 0 -> 0
        let d = day(sessions: [1000, 1200, 1800, 2000].map { Session(duration: $0, target: 1200) }, taken: 1)
        // median 1500, longest 2000 (<=1800? no: 200/2400 -> .9167) => 60*.9167*.75 = 41.25 + 40
        #expect(screenScore(d, ongoing: nil) == 81)
    }
    @Test func noBreakDueGivesFullAdherence() {
        #expect(screenScore(day(sessions: [Session(duration: 1900, target: 3600)]), ongoing: nil) == 100)
    }
    @Test func hiddenUnder30Minutes() {
        #expect(screenScore(day(active: 1700), ongoing: nil) == nil)
        #expect(screenScore(day(active: 1800), ongoing: Session(duration: 1200, target: 1200)) != nil)
    }
    @Test func ongoingSessionCounts() {
        #expect(screenScore(day(active: 4800), ongoing: Session(duration: 4800, target: 1200)) == 40)
    }
    @Test func noSessionsDisciplineIs60() {
        #expect(screenScore(day(), ongoing: nil) == 100)
    }
    @Test func bands() {
        #expect(scoreBand(80) == .green); #expect(scoreBand(79) == .amber)
        #expect(scoreBand(50) == .amber); #expect(scoreBand(49) == .red)
    }
}
