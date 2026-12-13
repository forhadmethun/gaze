import GazeCore
import SwiftUI

/// The Screen Score ring (spec §9): band colour, "—" while the score is unknown.
struct ScoreRing: View {
    var score: Int?
    var size: CGFloat = 160

    static func accessibilityLabel(_ score: Int?) -> String {
        guard let score else { return "Screen Score not yet available. After 30 min of work" }
        let word = switch scoreBand(score) { case .green: "good"; case .amber: "fair"; case .red: "poor" }
        return "Screen Score \(score), \(word)"
    }

    var body: some View {
        let color = score.map { QuickLookChipsView.color(scoreBand($0)) } ?? .secondary
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 14)
            Circle().trim(from: 0, to: Double(min(max(score ?? 0, 0), 100)) / 100)
                .stroke(color, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text(score.map(String.init) ?? "—").font(Tokens.number(size: 48, weight: .bold)).foregroundStyle(color)
                Text(score == nil ? "After 30 min of work" : "Screen Score").font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityLabel(score))
    }
}
