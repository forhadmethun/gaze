import AppKit
import GazeCore
import SwiftUI

/// The real `BreakView` and `ToastView`, scaled into a 16:10 mini display, bound to the in-progress settings.
struct LivePreview: View {
    var settings: GazeSettings
    var onPreviewBreak: () -> Void
    private static let display = CGSize(width: 1440, height: 900)

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space[3]) {
            Text("Preview").font(.headline)
            GeometryReader { geo in
                let scale = geo.size.width / Self.display.width
                ZStack(alignment: .topTrailing) {
                    BreakView(model: breakModel, screen: NSScreen.main)
                    ToastView(model: toastModel).padding(Tokens.space[4])
                }
                .frame(width: Self.display.width, height: Self.display.height)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            }
            .aspectRatio(16.0 / 10.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: Tokens.controlRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Tokens.controlRadius, style: .continuous).strokeBorder(.secondary.opacity(0.4)))
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel("Preview of a \(durationText(settings.shortBreak)) break with the heads-up toast")
            Text("\(durationText(settings.shortBreak)) break every \(durationText(settings.workInterval))")
                .font(.callout).foregroundStyle(.secondary)
            Button("Preview break", action: onPreviewBreak)
            Spacer()
        }
        .padding(Tokens.space[4])
    }

    private var breakModel: BreakViewModel {
        let total = settings.shortBreak
        let skip: SkipPolicy = switch settings.difficulty {
        case .casual: .anytime
        case .balanced: .after(5)
        case .hardcore: .none
        }
        let info = BreakInfo(kind: .short, total: total, remaining: total * 0.6, skip: skip,
                             endEarlyAt: skip == .none ? nil : 0.8 * total, snoozable: settings.difficulty != .hardcore)
        let m = BreakViewModel(info: info, headline: "Rest your eyes", idea: Idea(text: "Look at something 20 feet away.", symbol: "eye"),
                               snoozeOptions: settings.snoozeOptions)
        m.appearance = settings.appearance
        if settings.content.showEncouragement {
            m.encouragement = Encouragement(text: "Fall seven times, stand up eight.", by: "Japanese proverb")
        }
        return m
    }

    private var toastModel: ToastModel {
        let m = ToastModel()
        m.mode = .full
        m.secondsLeft = Int(settings.warnLead)
        m.warnLead = settings.warnLead
        m.snoozeOptions = settings.snoozeOptions
        m.canSnooze = settings.maxSnoozes > 0
        return m
    }
}
