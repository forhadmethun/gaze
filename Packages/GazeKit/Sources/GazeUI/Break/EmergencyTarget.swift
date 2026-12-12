import SwiftUI

/// Invisible 44×44 pt hit area. A 5 s long-press ends the break in every mode; a halo appears after 1 s of pressing.
public struct EmergencyTarget: View {
    var onTrigger: () -> Void
    @State private var pressing = false
    @State private var progress = 0.0

    public init(onTrigger: @escaping () -> Void) { self.onTrigger = onTrigger }

    public var body: some View {
        Color.clear
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
            .overlay {
                if progress > 0 {
                    Circle().trim(from: 0, to: progress)
                        .stroke(Color.primary.opacity(0.35), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(4)
                }
            }
            .onLongPressGesture(minimumDuration: 5, maximumDistance: 44, perform: onTrigger) { pressing = $0 }
            .task(id: pressing) {
                guard pressing else { progress = 0; return }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                progress = 0.2
                withAnimation(.linear(duration: 4)) { progress = 1 }
            }
            .accessibilityElement()
            .accessibilityLabel("Emergency exit")
            .accessibilityHint("Press and hold for 5 seconds to end the break")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, onTrigger)
    }
}
