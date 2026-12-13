import GazeCore
import Observation
import SwiftUI

/// What the toast panel shows: the full heads-up card, the compact pill, or the amber overtime pill.
public enum ToastMode: Equatable, Sendable {
    case hidden, full, compact, overtime(minutes: Int), plannedPrompt(PlannedPrompt), note(String)

    /// The compact pill returns at T−15 s (spec §9).
    public static let compactFrom = 15

    /// Derived from the scheduler state each run, so a missed `showToast` still shows the warning.
    /// `fullShowing`: the 10 s card is up. `autoHidden`: the card already timed out in this warning.
    public static func derive(state: SchedulerState, fullShowing: Bool, autoHidden: Bool, overtime: Int?,
                              plannedPrompt: PlannedPrompt? = nil, note: String? = nil) -> ToastMode {
        if let plannedPrompt { return .plannedPrompt(plannedPrompt) } // an open prompt outranks every other mode
        let left: Int
        switch state {
        case .warning(let n), .countdown(let n): left = n
        // The overtime pill: only while deferred, never with a hard reason (no pill during a call or a share).
        case .deferred(let reasons):
            if reasons.contains(where: \.isHard) { return .hidden }
            return overtime.map { .overtime(minutes: $0) } ?? note.map { .note($0) } ?? .hidden
        default: return note.map { .note($0) } ?? .hidden // lowest priority: the "finished while you were away" note
        }
        if fullShowing { return .full }
        return !autoHidden || left <= compactFrom ? .compact : .hidden
    }
}

@Observable @MainActor public final class ToastModel {
    public var mode: ToastMode = .hidden
    public var kind: BreakKind = .short
    public var secondsLeft = 0
    public var warnLead: TimeInterval = 60
    public var line = ToastView.defaultLine
    public var snoozeOptions: [TimeInterval] = []
    public var canSnooze = true
    public var onStartNow: () -> Void = {}
    public var onSnooze: (TimeInterval) -> Void = { _ in }
    public var onPromptStart: (UUID) -> Void = { _ in }
    public var onPromptSnooze: (UUID) -> Void = { _ in }
    public var onPromptSkip: (UUID) -> Void = { _ in }
    public init() {}
}

/// The heads-up toast (spec §9.3): `[◔ 0:40]  Short break soon — Your eyes will thank you.  [Start now] [Snooze ▾]`.
public struct ToastView: View {
    var model: ToastModel

    public init(model: ToastModel) { self.model = model }

    public static let defaultLine = "Almost time. Your eyes will thank you."

    /// The line for the n-th toast, rotating through `ContentSettings.toastLines`; empty falls back to the default.
    public static func line(from all: [String], index: Int) -> String {
        let lines = all.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return lines.isEmpty ? defaultLine : lines[((index % lines.count) + lines.count) % lines.count]
    }

    public static func snoozeLabel(_ seconds: TimeInterval) -> String { "+\(Int(seconds / 60))m" }

    public static func kindName(_ kind: BreakKind) -> String { kind.rawValue.capitalized }

    public static func overtimeText(minutes: Int) -> String { "You've been going \(minutes) min past your break" }

    public static func announcement(kind: BreakKind, secondsLeft: Int) -> String {
        "\(kindName(kind)) break in \(secondsLeft) second\(secondsLeft == 1 ? "" : "s")"
    }

    public static let promptButtons = ["Start now", "Snooze 5", "Skip today"]

    private static func minutesLeft(_ p: PlannedPrompt) -> Int { max(1, Int((p.remaining / 60).rounded())) }

    public static func promptTitle(_ p: PlannedPrompt) -> String { "\(p.name) — \(minutesLeft(p)) min left" }

    public static func promptAnnouncement(_ p: PlannedPrompt) -> String {
        let m = minutesLeft(p)
        return "\(p.name). \(m) minute\(m == 1 ? "" : "s") left. Start now, snooze 5 minutes, or skip today."
    }

    private var clock: String { String(format: "%d:%02d", model.secondsLeft / 60, model.secondsLeft % 60) }
    private var progress: Double { model.warnLead > 0 ? min(1, Double(model.secondsLeft) / model.warnLead) : 0 }

    public var body: some View {
        switch model.mode {
        case .hidden: EmptyView()
        case .full: full
        case .compact: compact
        case .overtime(let m): overtime(m)
        case .plannedPrompt(let p): prompt(p)
        case .note(let text): note(text)
        }
    }

    private var full: some View {
        VStack(alignment: .leading, spacing: Tokens.space[3]) {
            HStack(spacing: Tokens.space[3]) {
                ProgressRing(progress: progress, label: clock, size: 52, of: "the warning")
                VStack(alignment: .leading, spacing: Tokens.space[0]) {
                    Text("\(Self.kindName(model.kind)) break soon").font(.system(size: 15, weight: .semibold, design: .rounded))
                    Text(model.line).font(.system(size: 13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: Tokens.space[1]) {
                Spacer()
                if model.canSnooze && !model.snoozeOptions.isEmpty {
                    Menu {
                        ForEach(model.snoozeOptions, id: \.self) { s in Button(Self.snoozeLabel(s)) { model.onSnooze(s) } }
                    } label: {
                        Text("Snooze ▾").padding(.horizontal, Tokens.space[2]).frame(minHeight: 28)
                    }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                    .glassSurface(radius: Tokens.controlRadius)
                    .accessibilityLabel("Snooze")
                }
                Button(action: model.onStartNow) {
                    Text("Start now").padding(.horizontal, Tokens.space[2]).frame(minHeight: 28).contentShape(Rectangle())
                }
                .buttonStyle(.plain).glassSurface(radius: Tokens.controlRadius)
            }
            .font(.system(size: 13, weight: .medium))
        }
        .padding(Tokens.space[3])
        .frame(width: 360, alignment: .leading)
        .glassSurface()
    }

    private func prompt(_ p: PlannedPrompt) -> some View {
        let actions: [() -> Void] = [{ model.onPromptStart(p.id) }, { model.onPromptSnooze(p.id) }, { model.onPromptSkip(p.id) }]
        return VStack(alignment: .leading, spacing: Tokens.space[3]) {
            HStack(spacing: Tokens.space[3]) {
                Image(systemName: p.symbol).font(.system(size: 22)).frame(width: 36).accessibilityHidden(true)
                Text(Self.promptTitle(p)).font(.system(size: 15, weight: .semibold, design: .rounded))
            }
            HStack(spacing: Tokens.space[1]) {
                Spacer()
                ForEach(Array(Self.promptButtons.enumerated()), id: \.offset) { i, label in
                    Button(action: actions[i]) {
                        Text(label).padding(.horizontal, Tokens.space[2]).frame(minHeight: 28).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).glassSurface(radius: Tokens.controlRadius)
                }
            }
            .font(.system(size: 13, weight: .medium))
        }
        .padding(Tokens.space[3])
        .frame(width: 360, alignment: .leading)
        .glassSurface()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Self.promptAnnouncement(p))
    }

    private var compact: some View {
        HStack(spacing: Tokens.space[1]) {
            ProgressRing(progress: progress, label: "", size: 18, of: "the warning")
            Text("\(Self.kindName(model.kind)) break soon · \(clock)").font(Tokens.number(size: 13, weight: .medium))
        }
        .padding(.horizontal, Tokens.space[2]).padding(.vertical, Tokens.space[1])
        .glassSurface(radius: Tokens.controlRadius)
        .accessibilityElement(children: .combine)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 13, weight: .medium))
            .padding(.horizontal, Tokens.space[3]).padding(.vertical, Tokens.space[1])
            .glassSurface(radius: Tokens.controlRadius)
    }

    private func overtime(_ minutes: Int) -> some View {
        Text(Self.overtimeText(minutes: minutes)).font(.system(size: 13, weight: .medium))
            .padding(.horizontal, Tokens.space[3]).padding(.vertical, Tokens.space[1])
            .background(Color.orange.opacity(0.25), in: RoundedRectangle(cornerRadius: Tokens.controlRadius, style: .continuous))
            .glassSurface(radius: Tokens.controlRadius)
    }
}
