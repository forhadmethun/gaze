import GazeCore
import Observation
import SwiftUI

/// What the toast panel shows: the full heads-up card, the compact pill, or the amber overtime pill.
public enum ToastMode: Equatable, Sendable {
    case hidden, full, compact, overtime(minutes: Int)

    /// The compact pill returns at T−15 s (spec §9).
    public static let compactFrom = 15

    /// Derived from the scheduler state each run, so a missed `showToast` still shows the warning.
    /// `fullShowing`: the 10 s card is up. `autoHidden`: the card already timed out in this warning.
    public static func derive(state: SchedulerState, fullShowing: Bool, autoHidden: Bool, overtime: Int?) -> ToastMode {
        let left: Int
        switch state {
        case .warning(let n), .countdown(let n): left = n
        // The overtime pill: only while deferred, never with a hard reason (no pill during a call or a share).
        case .deferred(let reasons) where !reasons.contains(where: \.isHard): return overtime.map { .overtime(minutes: $0) } ?? .hidden
        default: return .hidden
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

    private var clock: String { String(format: "%d:%02d", model.secondsLeft / 60, model.secondsLeft % 60) }
    private var progress: Double { model.warnLead > 0 ? min(1, Double(model.secondsLeft) / model.warnLead) : 0 }

    public var body: some View {
        switch model.mode {
        case .hidden: EmptyView()
        case .full: full
        case .compact: compact
        case .overtime(let m): overtime(m)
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

    private var compact: some View {
        HStack(spacing: Tokens.space[1]) {
            ProgressRing(progress: progress, label: "", size: 18, of: "the warning")
            Text("\(Self.kindName(model.kind)) break soon · \(clock)").font(Tokens.number(size: 13, weight: .medium))
        }
        .padding(.horizontal, Tokens.space[2]).padding(.vertical, Tokens.space[1])
        .glassSurface(radius: Tokens.controlRadius)
        .accessibilityElement(children: .combine)
    }

    private func overtime(_ minutes: Int) -> some View {
        Text(Self.overtimeText(minutes: minutes)).font(.system(size: 13, weight: .medium))
            .padding(.horizontal, Tokens.space[3]).padding(.vertical, Tokens.space[1])
            .background(Color.orange.opacity(0.25), in: RoundedRectangle(cornerRadius: Tokens.controlRadius, style: .continuous))
            .glassSurface(radius: Tokens.controlRadius)
    }
}
