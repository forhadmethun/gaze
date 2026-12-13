import SwiftUI

/// Two rings grow from the centre to the orb's edge, clipped to the orb (the leading `diameter` square), plus a small
/// scale pop of the whole view. Reduce Motion: a 0.4 s opacity pulse, no rings. Pure SwiftUI: no Metal toolchain needed.
public struct RippleEffect: ViewModifier {
    let trigger: Int
    let diameter: CGFloat
    let reduceMotion: Bool

    /// 1 = rest (rings invisible, full opacity).
    private struct Values { var ring1 = 1.0, ring2 = 1.0, pop = 1.0, opacity = 1.0 }

    public init(trigger: Int, diameter: CGFloat, reduceMotion: Bool) {
        self.trigger = trigger; self.diameter = diameter; self.reduceMotion = reduceMotion
    }

    public func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: Values(), trigger: trigger) { view, v in
            view
                .overlay(alignment: .leading) { RippleRings(p: [v.ring1, v.ring2], diameter: diameter) }
                .scaleEffect(v.pop)
                .opacity(v.opacity)
        } keyframes: { _ in
            // No `if` in a keyframes builder: Reduce Motion keeps rings and pop at rest and pulses opacity instead.
            let rm = reduceMotion
            let spring = Spring(duration: 0.35, bounce: 0.15)
            KeyframeTrack(\.ring1) { MoveKeyframe(rm ? 1 : 0); CubicKeyframe(1, duration: 0.9) }
            KeyframeTrack(\.ring2) { MoveKeyframe(rm ? 1 : 0); LinearKeyframe(rm ? 1 : 0, duration: 0.2); CubicKeyframe(1, duration: 0.9) }
            KeyframeTrack(\.pop) { SpringKeyframe(rm ? 1 : 1.06, duration: 0.2, spring: spring); SpringKeyframe(1, duration: 0.3, spring: spring) }
            KeyframeTrack(\.opacity) { CubicKeyframe(rm ? 0.6 : 1, duration: 0.2); CubicKeyframe(1, duration: 0.2) }
        }
    }
}

private struct RippleRings: View {
    let p: [Double]
    let diameter: CGFloat
    var body: some View {
        ZStack {
            ForEach(Array(p.enumerated()), id: \.offset) { _, p in
                Circle().stroke(.white.opacity(0.5 * (1 - p)), lineWidth: 1.5)
                    .frame(width: diameter, height: diameter)
                    .scaleEffect(p)
            }
        }
        .frame(width: diameter, height: diameter)
        .clipShape(Circle())
        .allowsHitTesting(false)
    }
}

private struct RippleModifier: ViewModifier {
    let trigger: Int
    let diameter: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View { content.modifier(RippleEffect(trigger: trigger, diameter: diameter, reduceMotion: reduceMotion)) }
}

extension View {
    public func ripple(trigger: Int, diameter: CGFloat) -> some View { modifier(RippleModifier(trigger: trigger, diameter: diameter)) }
}
