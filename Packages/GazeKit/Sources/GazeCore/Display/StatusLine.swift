import Foundation

/// The one-line answer of the "Get status" intent.
public enum StatusLine {
    public static func text(state: SchedulerState, secondsUntilDue: TimeInterval, nextKind: BreakKind, score: Int?) -> String {
        let minutes = Int((max(0, secondsUntilDue) / 60).rounded(.up))
        return "\(label(state, secondsUntilDue: secondsUntilDue, nextKind: nextKind)) · next break in \(minutes) min · score \(score.map(String.init) ?? "—")"
    }

    private static func label(_ state: SchedulerState, secondsUntilDue: TimeInterval, nextKind: BreakKind) -> String {
        switch state {
        case .stopped: return "Stopped"
        case .outsideOfficeHours: return "Outside office hours"
        case .working, .warning, .countdown, .holdingOff: return "Working" // the menu bar text here is the countdown, which the next field already says
        default:
            return MenuBarFormatter.title(state: state, secondsUntilDue: secondsUntilDue, secondsSinceBreak: 0, nextKind: nextKind,
                                          mode: .untilBreak, style: .text) ?? "Gaze"
        }
    }
}
