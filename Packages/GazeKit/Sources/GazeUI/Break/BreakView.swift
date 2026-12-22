import AppKit
import GazeCore
import SwiftUI

public enum BreakButton: Hashable, Sendable { case skip, skipDisabled, endEarly, snooze }

/// The full-screen break (spec §9 Break screen).
public struct BreakView: View {
    var model: BreakViewModel
    /// This panel's display, for the per-screen wallpaper.
    var screen: NSScreen?
    /// This display's still for a split-the-screen break; nil shows the texture.
    var still: CGImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    @State private var opened = false

    public init(model: BreakViewModel, screen: NSScreen? = nil, still: CGImage? = nil) {
        self.model = model; self.screen = screen; self.still = still
    }

    /// Which pills show. `.none` (Hardcore) shows nothing at all.
    public static func visibleButtons(for info: BreakInfo) -> Set<BreakButton> {
        var set: Set<BreakButton> = []
        switch info.skip {
        case .none: return []
        case .anytime: set.insert(.skip)
        case .after(let t): set.insert(info.elapsed >= t ? .skip : .skipDisabled)
        }
        if let at = info.endEarlyAt, info.elapsed >= at { set.insert(.endEarly) }
        if info.snoozable { set.insert(.snooze) }
        return set
    }

    /// Only a break that ran its course (or was ended early) says "Welcome back".
    public static func showsWelcomeBack(after outcome: BreakOutcome) -> Bool {
        switch outcome {
        case .taken, .endedEarly, .endedByCall(taken: true): true
        case .skipped, .snoozed, .emergency, .endedByCall(taken: false): false
        }
    }

    /// VoiceOver text, e.g. "Break started, 20 seconds".
    public static func announcement(total: TimeInterval) -> String {
        let n = Int(total.rounded())
        guard n >= 60 else { return "Break started, \(n) second\(n == 1 ? "" : "s")" }
        let m = (n + 30) / 60 // nearest minute
        return "Break started, \(m) minute\(m == 1 ? "" : "s")"
    }

    /// Keys the break panel handles. Plain ⎋, ⏎ or keypad Enter only: a modified key is not a break command.
    public enum KeyAction: Equatable, Sendable {
        case escape, enter
        public init?(keyCode: UInt16, hasModifiers: Bool) {
            guard !hasModifiers else { return nil }
            switch keyCode {
            case 53: self = .escape
            case 36, 76: self = .enter // return, keypad enter
            default: return nil
            }
        }
    }

    /// The button a key presses, if that button is currently available.
    public static func action(for key: KeyAction, info: BreakInfo) -> BreakButton? {
        let wanted: BreakButton = key == .escape ? .skip : .endEarly
        return visibleButtons(for: info).contains(wanted) ? wanted : nil
    }

    public var body: some View {
        ZStack {
            background
            BreakText(model: model)
                .opacity(appeared ? 1 : 0)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.98)
        }
        .overlay(alignment: .bottom) { if !model.welcomeBack { pills(Self.visibleButtons(for: model.info)) } }
        .overlay(alignment: .topLeading) { EmergencyTarget(onTrigger: model.onEmergency).padding(Tokens.space[3]) }
        .onAppear {
            withAnimation(.easeOut(duration: 0.6)) { appeared = true }
            // One run-loop turn later, so the halves' spring doesn't play before the window is on screen.
            DispatchQueue.main.async { opened = true }
        }
    }

    /// Only the background layer changes for a split break: text, pills and the emergency target stay above it.
    /// The halves open once the panel appears and close when "Welcome back" shows.
    @ViewBuilder private var background: some View {
        let a = model.appearance
        if case .split = a.background {
            SplitScreenView(still: still, open: opened && !model.welcomeBack, reduceMotion: reduceMotion) {
                BackgroundView(a.background, screen: screen, dim: a.dim, blur: a.blur)
            }
        } else {
            BackgroundView(a.background, screen: screen, dim: a.dim, blur: a.blur)
        }
    }

    private func pills(_ buttons: Set<BreakButton>) -> some View {
        HStack(spacing: Tokens.space[2]) {
            if buttons.contains(.skip) || buttons.contains(.skipDisabled) {
                pill("Skip", action: model.onSkip).disabled(buttons.contains(.skipDisabled))
            }
            if buttons.contains(.endEarly) { pill("End early", action: model.onEndEarly) }
            if buttons.contains(.snooze) {
                Menu {
                    ForEach(model.snoozeOptions, id: \.self) { s in Button("\(Int(s / 60)) min") { model.onSnooze(s) } }
                } label: {
                    Text("Snooze ▾").padding(.horizontal, Tokens.space[3]).frame(minHeight: 32)
                }
                .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                .glassSurface(radius: Tokens.controlRadius)
                .accessibilityLabel("Snooze")
            }
        }
        .font(.system(size: 15, weight: .medium))
        .padding(.bottom, Tokens.space[5] * 2)
    }

    private func pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).padding(.horizontal, Tokens.space[3]).frame(minHeight: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .glassSurface(radius: Tokens.controlRadius)
    }
}

/// The centred column: timer, headline, idea and the encouraging line.
struct BreakText: View {
    var model: BreakViewModel
    /// The buttons' height plus their bottom padding. Kept free above as well, because the column is centred.
    private static let buttonZone = 32 + Tokens.space[5] * 2

    var body: some View {
        Group {
            if model.welcomeBack {
                Text("Welcome back").font(.system(size: 44, weight: .semibold, design: .rounded))
            } else if let line = model.encouragement {
                // Too small a display loses the line, never the timer or the buttons.
                ViewThatFits(in: .vertical) {
                    VStack(spacing: Tokens.space[5]) { column; encouragement(line) }.padding(.vertical, Self.buttonZone)
                    VStack(spacing: Tokens.space[5]) { column }
                }
            } else {
                VStack(spacing: Tokens.space[5]) { column }
            }
        }
        .multilineTextAlignment(.center)
        .padding(Tokens.space[5])
    }

    @ViewBuilder private var column: some View {
        let info = model.info
        let left = Int(max(0, info.remaining).rounded(.up))
        ProgressRing(progress: info.total > 0 ? info.elapsed / info.total : 1,
                     label: String(format: "%d:%02d", left / 60, left % 60), size: 220, of: "the break")
        Text(model.headline).font(.system(size: 44, weight: .semibold, design: .rounded))
            .lineLimit(3).minimumScaleFactor(0.5)
        if let idea = model.idea { Label(idea.text, systemImage: idea.symbol).font(.system(size: 20)).foregroundStyle(.secondary)
            .lineLimit(2).minimumScaleFactor(0.5) }
    }

    private func encouragement(_ line: Encouragement) -> some View {
        VStack(spacing: Tokens.space[1]) {
            Text(line.display).font(.system(size: 18)).lineLimit(2).minimumScaleFactor(0.5)
            if let credit = line.credit { Text(credit).font(.system(size: 14)).lineLimit(1).minimumScaleFactor(0.5) }
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: 760)
        .accessibilityElement(children: .combine)
    }
}
