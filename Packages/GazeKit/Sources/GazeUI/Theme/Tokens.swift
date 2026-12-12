import SwiftUI

/// Design tokens (spec §9).
public enum Tokens {
    public static let cardRadius: CGFloat = 22, controlRadius: CGFloat = 12
    public static let space: [CGFloat] = [4, 8, 12, 16, 24, 32]
    public static let spring = Animation.spring(duration: 0.35, bounce: 0.15)
    /// SF Rounded with monospaced digits, for every number.
    public static func number(size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
}
