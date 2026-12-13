import CoreGraphics
import GazeCore
@testable import GazeUI
import SwiftUI
import Testing

@MainActor struct ToastRenderTests {
    @Test(arguments: [ToastMode.full, .compact, .overtime(minutes: 10)], [ColorScheme.light, .dark])
    func rendersToast(mode: ToastMode, scheme: ColorScheme) {
        let model = ToastModel()
        model.mode = mode
        model.secondsLeft = 40
        model.snoozeOptions = [60, 300, 900]
        let renderer = ImageRenderer(content: ToastView(model: model).environment(\.colorScheme, scheme))
        #expect(renderer.nsImage != nil)
    }

    @Test(arguments: [3, nil] as [Int?], [ColorScheme.light, .dark])
    func rendersCursorPill(count: Int?, scheme: ColorScheme) {
        let model = CursorPillModel()
        model.count = count
        let renderer = ImageRenderer(content: CursorPillView(model: model).environment(\.colorScheme, scheme))
        #expect(renderer.nsImage != nil)
    }

    @Test func noteToastRenders() {
        let model = ToastModel()
        model.mode = .note("Break finished while you were away")
        #expect(ImageRenderer(content: ToastView(model: model)).nsImage != nil)
    }

    @Test func noteIsLowestPriority() {
        let note = "n"
        #expect(ToastMode.derive(state: .working, fullShowing: false, autoHidden: false, overtime: nil, note: note) == .note(note))
        #expect(ToastMode.derive(state: .warning(secondsLeft: 30), fullShowing: true, autoHidden: false, overtime: nil, note: note) == .full)
        #expect(ToastMode.derive(state: .deferred([.fullscreen(app: "Safari")]), fullShowing: false, autoHidden: false, overtime: 10, note: note)
                == .overtime(minutes: 10))
        #expect(ToastMode.derive(state: .deferred([.meeting(app: "Zoom")]), fullShowing: false, autoHidden: false, overtime: nil, note: note) == .hidden)
    }

    @Test func modeFollowsSchedulerState() {
        // Not in a warning: hidden, or the overtime pill.
        #expect(ToastMode.derive(state: .working, fullShowing: true, autoHidden: false, overtime: nil) == .hidden)
        #expect(ToastMode.derive(state: .deferred([.fullscreen(app: "Safari")]), fullShowing: false, autoHidden: false, overtime: 10)
                == .overtime(minutes: 10))
        // Overtime pill only while deferred, and never with a hard reason (spec §9.3).
        #expect(ToastMode.derive(state: .working, fullShowing: false, autoHidden: false, overtime: 10) == .hidden)
        #expect(ToastMode.derive(state: .paused(until: nil), fullShowing: false, autoHidden: false, overtime: 10) == .hidden)
        #expect(ToastMode.derive(state: .deferred([.video(app: "TV"), .meeting(app: "Zoom")]), fullShowing: false,
                                 autoHidden: false, overtime: 10) == .hidden)
        // The 10 s card, then nothing until T−15, then the compact pill.
        #expect(ToastMode.derive(state: .warning(secondsLeft: 55), fullShowing: true, autoHidden: false, overtime: nil) == .full)
        #expect(ToastMode.derive(state: .warning(secondsLeft: 40), fullShowing: false, autoHidden: true, overtime: nil) == .hidden)
        #expect(ToastMode.derive(state: .warning(secondsLeft: 15), fullShowing: false, autoHidden: true, overtime: nil) == .compact)
        #expect(ToastMode.derive(state: .countdown(3), fullShowing: false, autoHidden: true, overtime: nil) == .compact)
        // A warning with no card shown (countdown back to warning, or a hang): compact pill at once.
        #expect(ToastMode.derive(state: .warning(secondsLeft: 40), fullShowing: false, autoHidden: false, overtime: nil) == .compact)
        // Warning wins over a pending overtime pill.
        #expect(ToastMode.derive(state: .warning(secondsLeft: 15), fullShowing: false, autoHidden: false, overtime: 10) == .compact)
    }

    private static let prompt = PlannedPrompt(id: UUID(), name: "Lunch", symbol: "fork.knife", remaining: 1500)

    @Test func plannedPromptTakesPriorityOverEveryMode() {
        let p = Self.prompt
        for state in [SchedulerState.working, .warning(secondsLeft: 40), .countdown(3), .deferred([.video(app: "TV")]), .paused(until: nil)] {
            #expect(ToastMode.derive(state: state, fullShowing: true, autoHidden: false, overtime: 10, plannedPrompt: p) == .plannedPrompt(p))
        }
        #expect(ToastMode.derive(state: .working, fullShowing: false, autoHidden: false, overtime: nil, plannedPrompt: nil) == .hidden)
    }

    @Test func plannedPromptCopyAndButtons() {
        #expect(ToastView.promptTitle(Self.prompt) == "Lunch — 25 min left")
        #expect(ToastView.promptAnnouncement(Self.prompt) == "Lunch. 25 minutes left. Start now, snooze 5 minutes, or skip today.")
        #expect(ToastView.promptButtons == ["Start now", "Snooze 5", "Skip today"])
        let model = ToastModel()
        model.mode = .plannedPrompt(Self.prompt)
        for scheme in [ColorScheme.light, .dark] {
            #expect(ImageRenderer(content: ToastView(model: model).environment(\.colorScheme, scheme)).nsImage != nil)
        }
    }

    @Test func linesRotate() {
        #expect(ToastView.line(from: [], index: 3) == ToastView.defaultLine)
        #expect(ToastView.line(from: ["", "  "], index: 0) == ToastView.defaultLine)
        #expect(ToastView.line(from: ["a", "", "b"], index: 1) == "b")
        #expect(ToastView.line(from: ["a", "b"], index: 0) == "a")
        #expect(ToastView.line(from: ["a", "b"], index: 3) == "b")
    }

    @Test func labels() {
        #expect([60.0, 300, 900].map(ToastView.snoozeLabel) == ["+1m", "+5m", "+15m"])
        #expect(ToastView.overtimeText(minutes: 10) == "You've been going 10 min past your break")
        #expect(ToastView.announcement(kind: .short, secondsLeft: 60) == "Short break in 60 seconds")
        #expect(ToastView.announcement(kind: .long, secondsLeft: 1) == "Long break in 1 second")
    }

    @Test func pillSitsBottomRightOfPointerAndStaysOnScreen() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800), size = CGSize(width: 120, height: 30)
        #expect(CursorPillView.origin(mouse: CGPoint(x: 500, y: 400), size: size, screen: screen) == CGPoint(x: 524, y: 346))
        // Right and bottom edges.
        #expect(CursorPillView.origin(mouse: CGPoint(x: 990, y: 10), size: size, screen: screen) == CGPoint(x: 880, y: 0))
        // A second screen to the left, with negative coordinates.
        let left = CGRect(x: -1000, y: 0, width: 1000, height: 800)
        #expect(CursorPillView.origin(mouse: CGPoint(x: -10, y: 790), size: size, screen: left) == CGPoint(x: -120, y: 736))
    }
}
