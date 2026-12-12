import GazeCore
import SwiftUI

public enum BreakButton: Hashable, Sendable { case skip, skipDisabled, endEarly, snooze }

/// The full-screen break (spec §9 Break screen).
public struct BreakView: View {
    var model: BreakViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    public init(model: BreakViewModel) { self.model = model }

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

    public var body: some View {
        let info = model.info
        let left = Int(max(0, info.remaining).rounded(.up))
        ZStack {
            Rectangle().fill(.background)
            // shortcut: placeholder gradient until Task 16 adds Backgrounds.
            LinearGradient(colors: [.mint.opacity(0.5), .teal.opacity(0.35), .indigo.opacity(0.45)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: Tokens.space[5]) {
                if model.welcomeBack {
                    Text("Welcome back").font(.system(size: 44, weight: .semibold, design: .rounded))
                } else {
                    ProgressRing(progress: info.total > 0 ? info.elapsed / info.total : 1,
                                 label: String(format: "%d:%02d", left / 60, left % 60), size: 220, of: "the break")
                    Text(model.headline).font(.system(size: 44, weight: .semibold, design: .rounded))
                    if let idea = model.idea { Text(idea).font(.system(size: 20)).foregroundStyle(.secondary) }
                }
            }
            .multilineTextAlignment(.center)
            .padding(Tokens.space[5])
            .opacity(appeared ? 1 : 0)
            .scaleEffect(appeared || reduceMotion ? 1 : 0.98)
        }
        .overlay(alignment: .bottom) { if !model.welcomeBack { pills(Self.visibleButtons(for: info)) } }
        .overlay(alignment: .topLeading) { EmergencyTarget(onTrigger: model.onEmergency).padding(Tokens.space[3]) }
        .onAppear { withAnimation(.easeOut(duration: 0.6)) { appeared = true } }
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
