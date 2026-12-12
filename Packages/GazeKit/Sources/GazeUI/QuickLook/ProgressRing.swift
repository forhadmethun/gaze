import SwiftUI

/// Elapsed-work ring with the countdown in the middle.
public struct ProgressRing: View {
    var progress: Double
    var label: String
    var size: CGFloat
    var of: String

    /// `of` names what the ring measures, for VoiceOver.
    public init(progress: Double, label: String, size: CGFloat = 96, of: String = "the work interval") {
        self.progress = progress; self.label = label; self.size = size; self.of = of
    }

    public var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.12), lineWidth: 6)
            Circle().trim(from: 0, to: progress)
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(Tokens.spring, value: progress)
            Text(label).font(Tokens.number(size: size * 0.2)).minimumScaleFactor(0.5).padding(Tokens.space[2])
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(Int(progress * 100)) percent of \(of)")
    }
}
