import SwiftUI

/// Two rings grow from the centre to the orb's edge, clipped to the orb, plus a small scale pop.
/// Reduce Motion: a 0.4 s opacity pulse, no rings. Pure SwiftUI: no Metal toolchain is needed.
public struct RippleEffect: ViewModifier {
    let trigger: Int
    let diameter: CGFloat
    let reduceMotion: Bool
    @State private var rings: [CGFloat] = [1, 1] // 0 = start, 1 = done
    @State private var pop: CGFloat = 1
    @State private var pulse = false

    public init(trigger: Int, diameter: CGFloat, reduceMotion: Bool) {
        self.trigger = trigger; self.diameter = diameter; self.reduceMotion = reduceMotion
    }

    public func body(content: Content) -> some View {
        content
            .overlay {
                ZStack {
                    ForEach(0..<2, id: \.self) { i in
                        Circle().stroke(.white.opacity(0.5 * (1 - rings[i])), lineWidth: 1.5)
                            .frame(width: diameter, height: diameter)
                            .scaleEffect(rings[i])
                    }
                }
                .frame(width: diameter, height: diameter)
                .clipShape(Circle())
                .allowsHitTesting(false)
            }
            .scaleEffect(pop)
            .opacity(pulse ? 0.6 : 1)
            .onChange(of: trigger) { _, new in if new > 0 { play() } }
    }

    private func play() {
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.2)) { pulse = true } completion: {
                withAnimation(.easeIn(duration: 0.2)) { pulse = false }
            }
            return
        }
        for i in 0..<2 {
            rings[i] = 0
            withAnimation(.easeOut(duration: 0.9).delay(0.2 * Double(i))) { rings[i] = 1 }
        }
        withAnimation(.spring(duration: 0.35, bounce: 0.15)) { pop = 1.06 } completion: {
            withAnimation(.spring(duration: 0.35, bounce: 0.15)) { pop = 1 }
        }
    }
}

extension View {
    public func ripple(trigger: Int, diameter: CGFloat) -> some View {
        modifier(RippleEffect(trigger: trigger, diameter: diameter, reduceMotion: false))
    }
}
