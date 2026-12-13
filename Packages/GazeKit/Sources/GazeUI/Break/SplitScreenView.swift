import SwiftUI

/// The split-the-screen break background: a still of the screen splits at the middle and the halves slide apart
/// (each by 30% of the height), revealing `content` (the texture). Without a still it is just `content`.
/// The halves never take clicks, so everything layered above them keeps working.
public struct SplitScreenView<Content: View>: View {
    let still: CGImage?
    let open: Bool
    let reduceMotion: Bool
    let content: Content

    public init(still: CGImage?, open: Bool, reduceMotion: Bool, @ViewBuilder content: () -> Content) {
        self.still = still; self.open = open; self.reduceMotion = reduceMotion; self.content = content()
    }

    public var body: some View {
        ZStack {
            content
            if let still {
                GeometryReader { geo in
                    if reduceMotion {
                        Image(decorative: still, scale: 1).resizable().opacity(open ? 0 : 1) // cross-fade to the texture
                    } else {
                        half(still, top: true, geo.size).offset(y: open ? -geo.size.height * 0.3 : 0)
                        half(still, top: false, geo.size).offset(y: open ? geo.size.height * 0.3 : 0)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.6) : open ? .spring(duration: 0.9, bounce: 0.2) : .easeInOut(duration: 0.6),
                   value: open)
    }

    /// The top or bottom half of the still, in place.
    private func half(_ still: CGImage, top: Bool, _ size: CGSize) -> some View {
        Image(decorative: still, scale: 1).resizable()
            .frame(width: size.width, height: size.height)
            .frame(width: size.width, height: size.height / 2, alignment: top ? .top : .bottom)
            .clipped()
            .frame(width: size.width, height: size.height, alignment: top ? .top : .bottom)
    }
}
