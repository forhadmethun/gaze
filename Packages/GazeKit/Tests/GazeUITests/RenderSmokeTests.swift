import GazeCore
@testable import GazeUI
import SwiftUI
import Testing

@MainActor struct RenderSmokeTests {
    private func info(_ skip: SkipPolicy, elapsed: TimeInterval = 0, endEarlyAt: TimeInterval? = nil, snoozable: Bool = false) -> BreakInfo {
        BreakInfo(kind: .short, total: 20, remaining: 20 - elapsed, skip: skip, endEarlyAt: endEarlyAt, snoozable: snoozable)
    }

    @Test(arguments: [SkipPolicy.anytime, .after(5), .none], [ColorScheme.light, .dark])
    func rendersBreakView(skip: SkipPolicy, scheme: ColorScheme) {
        let model = BreakViewModel(info: info(skip), headline: "Rest your eyes", idea: "Look at something far away.",
                                   snoozeOptions: [60, 300])
        let renderer = ImageRenderer(content: BreakView(model: model).frame(width: 1440, height: 900).environment(\.colorScheme, scheme))
        #expect(renderer.nsImage != nil)
    }

    @Test func hardcoreHasNoButtons() {
        #expect(BreakView.visibleButtons(for: info(.none)) == [])
        // .none hides everything, even if a caller set the other fields.
        #expect(BreakView.visibleButtons(for: info(.none, endEarlyAt: 0, snoozable: true)) == [])
    }

    @Test func skipDisabledUntilAfterElapses() {
        #expect(BreakView.visibleButtons(for: info(.after(5), elapsed: 2)) == [.skipDisabled])
        #expect(BreakView.visibleButtons(for: info(.after(5), elapsed: 5)) == [.skip])
    }

    @Test func anytimeEndEarlyAndSnooze() {
        #expect(BreakView.visibleButtons(for: info(.anytime, elapsed: 10, endEarlyAt: 16, snoozable: true)) == [.skip, .snooze])
        #expect(BreakView.visibleButtons(for: info(.anytime, elapsed: 16, endEarlyAt: 16)) == [.skip, .endEarly])
    }

    @Test func welcomeBackOnlyAfterACompletedBreak() {
        for o: BreakOutcome in [.taken, .endedEarly, .endedByCall(taken: true)] { #expect(BreakView.showsWelcomeBack(after: o)) }
        for o: BreakOutcome in [.skipped, .snoozed, .emergency, .endedByCall(taken: false)] { #expect(!BreakView.showsWelcomeBack(after: o)) }
    }

    @Test func announcementPluralizesAndRounds() {
        #expect(BreakView.announcement(total: 20) == "Break started, 20 seconds")
        #expect(BreakView.announcement(total: 1) == "Break started, 1 second")
        #expect(BreakView.announcement(total: 60) == "Break started, 1 minute")
        #expect(BreakView.announcement(total: 90) == "Break started, 2 minutes")
        #expect(BreakView.announcement(total: 300) == "Break started, 5 minutes")
    }

    @Test func keysOnlyWithoutModifiers() {
        #expect(BreakView.KeyAction(keyCode: 53, hasModifiers: false) == .escape)
        #expect(BreakView.KeyAction(keyCode: 76, hasModifiers: false) == .enter)
        #expect(BreakView.KeyAction(keyCode: 36, hasModifiers: true) == nil)
        #expect(BreakView.KeyAction(keyCode: 53, hasModifiers: true) == nil)
        #expect(BreakView.KeyAction(keyCode: 0, hasModifiers: false) == nil)
    }

    @Test func keysMapToAvailableButtons() {
        #expect(BreakView.action(for: .escape, info: info(.after(5), elapsed: 2)) == nil)
        #expect(BreakView.action(for: .escape, info: info(.after(5), elapsed: 6)) == .skip)
        #expect(BreakView.action(for: .escape, info: info(.none)) == nil)
        #expect(BreakView.action(for: .enter, info: info(.anytime, elapsed: 16, endEarlyAt: 16)) == .endEarly)
        #expect(BreakView.action(for: .enter, info: info(.none, elapsed: 16, endEarlyAt: 16)) == nil)
    }
}
