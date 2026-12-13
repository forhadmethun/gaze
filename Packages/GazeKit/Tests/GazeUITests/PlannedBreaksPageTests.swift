import Foundation
import GazeCore
@testable import GazeUI
import Testing

@MainActor struct PlannedBreaksPageTests {
    private func plan(_ name: String, hour: Int, days: Set<Int> = [2], enabled: Bool = true) -> PlannedBreak {
        PlannedBreak(name: name, start: DateComponents(hour: hour, minute: 0), duration: 1800, days: days, enabled: enabled)
    }

    @Test func overlapNamesTheEarlierEnabledBreak() {
        let all = [plan("A", hour: 12), plan("B", hour: 12), plan("C", hour: 14)]
        #expect(PlannedBreaksPage.overlapName(at: 0, in: all) == nil)
        #expect(PlannedBreaksPage.overlapName(at: 1, in: all) == "A")
        #expect(PlannedBreaksPage.overlapName(at: 2, in: all) == nil)
    }

    @Test func disabledOrOtherDayDoesNotOverlap() {
        #expect(PlannedBreaksPage.overlapName(at: 1, in: [plan("A", hour: 12, enabled: false), plan("B", hour: 12)]) == nil)
        #expect(PlannedBreaksPage.overlapName(at: 1, in: [plan("A", hour: 12), plan("B", hour: 12, days: [3])]) == nil)
    }
}
