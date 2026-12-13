import SwiftUI

/// Glass on macOS 26+, `.ultraThinMaterial` plus a 0.5 pt hairline on 15, a solid fill with Increase Contrast.
public struct GlassSurface: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    var radius: CGFloat
    /// Lets glass shapes morph into each other inside a `GlassEffectContainer` (macOS 26 only).
    var morph: (id: UUID, namespace: Namespace.ID)?

    public init(radius: CGFloat = Tokens.cardRadius, morph: (id: UUID, namespace: Namespace.ID)? = nil) {
        self.radius = radius; self.morph = morph
    }

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if contrast == .increased {
            content.background(Color(nsColor: .windowBackgroundColor), in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.6), lineWidth: 1))
        } else if #available(macOS 26, *) {
            if let morph {
                glassID(content.glassEffect(.regular, in: shape), morph.id, morph.namespace)
            } else {
                content.glassEffect(.regular, in: shape)
            }
        } else {
            content.background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))
        }
    }
}

/// Keeps `glassEffectID` out of the ViewBuilder branch.
@available(macOS 26, *)
private func glassID<V: View>(_ v: V, _ id: UUID, _ ns: Namespace.ID) -> some View { v.glassEffectID(id, in: ns) }

extension View {
    public func glassSurface(radius: CGFloat = Tokens.cardRadius, morph: (id: UUID, namespace: Namespace.ID)? = nil) -> some View {
        modifier(GlassSurface(radius: radius, morph: morph))
    }
}
