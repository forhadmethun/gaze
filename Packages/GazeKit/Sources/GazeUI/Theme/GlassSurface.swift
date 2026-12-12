import SwiftUI

/// Glass on macOS 26+, `.ultraThinMaterial` plus a 0.5 pt hairline on 15, a solid fill with Increase Contrast.
public struct GlassSurface: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    var radius: CGFloat

    public init(radius: CGFloat = Tokens.cardRadius) { self.radius = radius }

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if contrast == .increased {
            content.background(Color(nsColor: .windowBackgroundColor), in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.6), lineWidth: 1))
        } else if #available(macOS 26, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))
        }
    }
}

extension View {
    public func glassSurface(radius: CGFloat = Tokens.cardRadius) -> some View { modifier(GlassSurface(radius: radius)) }
}
