import AppKit
import GazeCore
import ImageIO
import SwiftUI

extension BackgroundChoice {
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic"]

    /// Settles a choice that must be the same on every screen for one break: a folder becomes one random image
    /// (picked once, here), or the slate fallback if the folder is unreadable or has no images.
    /// Does file I/O: call off the main thread.
    nonisolated public func resolvedForBreak() -> BackgroundChoice {
        guard case .folder(let dir) = self else { return self }
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        let images = files.filter { Self.imageExtensions.contains($0.pathExtension.lowercased()) }
        return images.randomElement().map { .image($0) } ?? .gradient(.slate)
    }
}

extension GradientPreset {
    /// Original palettes (top-leading to bottom-trailing).
    var colors: [Color] {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }
        return switch self {
        case .dawn: [c(255, 183, 130), c(247, 122, 140), c(120, 100, 190)]
        case .lagoon: [c(64, 201, 198), c(32, 120, 180), c(24, 52, 120)]
        case .forest: [c(120, 190, 120), c(40, 110, 85), c(16, 50, 52)]
        case .dusk: [c(90, 80, 170), c(160, 80, 150), c(40, 30, 80)]
        case .ember: [c(250, 170, 80), c(220, 80, 60), c(90, 25, 45)]
        case .slate: [c(110, 125, 145), c(60, 72, 92), c(28, 34, 46)]
        case .mint: [c(190, 240, 215), c(100, 205, 180), c(40, 130, 140)]
        case .plum: [c(190, 120, 200), c(110, 60, 150), c(40, 24, 80)]
        }
    }
}

extension AnimatedPreset {
    /// Nine colours, row by row, for the 3×3 mesh; nil for the drawn scenes (`AnimatedScene`).
    var meshColors: [Color]? {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }
        return switch self {
        case .aurora: [c(20, 40, 90), c(30, 140, 150), c(40, 60, 130), c(40, 170, 140), c(90, 120, 200), c(110, 70, 170),
                       c(20, 70, 110), c(60, 190, 160), c(30, 40, 100)]
        case .nebula: [c(50, 20, 90), c(170, 70, 160), c(40, 30, 110), c(210, 90, 130), c(80, 50, 160), c(240, 140, 110),
                       c(30, 20, 70), c(120, 60, 170), c(60, 30, 100)]
        case .drift: [c(250, 200, 150), c(240, 150, 150), c(190, 150, 210), c(245, 170, 120), c(220, 120, 160), c(140, 140, 220),
                      c(230, 140, 130), c(170, 110, 190), c(110, 120, 200)]
        case .starfield, .embers, .waves: nil
        }
    }
}

/// The break (and preview) background: dim and blur apply to every choice.
public struct BackgroundView: View {
    private let choice: BackgroundChoice
    private let screen: NSScreen?
    private let dim: Double, blur: Double
    private let thumbnail: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var image: CGImage?
    @State private var tile: CGImage?
    @State private var occluded = false

    /// `thumbnail` renders static, small, with no dim or blur: for the gallery.
    public init(_ choice: BackgroundChoice, screen: NSScreen?, dim: Double = 0, blur: Double = 0, thumbnail: Bool = false) {
        self.choice = choice; self.screen = screen; self.dim = dim; self.blur = blur; self.thumbnail = thumbnail
    }

    public var body: some View {
        ZStack {
            content.transition(.opacity)
            Color.black.opacity(dim)
        }
        .background(WindowOcclusion(occluded: $occluded))
        .clipped()
        .animation(.easeOut(duration: 0.6), value: image != nil) // fade the photo in over the fallback
        .task(id: choice) { await loadImageIfNeeded() }
        .task(id: textureKey) { await loadTile() }
    }

    @ViewBuilder private var content: some View {
        switch choice {
        case .gradient(let p): gradient(p)
        case .animated(let p):
            if let colors = p.meshColors { mesh(colors) } else {
                // No blur: it would smear the particles away.
                AnimatedScene(preset: p, animate: !thumbnail && !reduceMotion, paused: occluded)
            }
        case .texture(let k), .split(let k): texture(k) // the split animation is drawn by the break view
        case .wallpaper, .image, .folder:
            if let image {
                Color.clear.overlay { Image(decorative: image, scale: 1).resizable().scaledToFill() }
                    .clipped().blur(radius: blur, opaque: true)
            } else {
                gradient(.slate)
            }
        }
    }

    /// The seamless tile, repeated. Blur is skipped: it would only smear the material. Sheen and shading are one
    /// gradient per screen, not part of the tile, so they never repeat.
    private func texture(_ k: TextureKind) -> some View {
        return GeometryReader { geo in
            let r = max(geo.size.width, geo.size.height)
            ZStack {
                if let tile, thumbnail { // a small corner of the pattern, not a seamless tile: fill, never repeat
                    Color.clear.overlay { Image(decorative: tile, scale: textureScale).resizable().scaledToFill() }.clipped()
                } else if let tile { Image(decorative: tile, scale: textureScale).resizable(resizingMode: .tile) } else {
                    let c = TextureRenderer.baseColor(k)
                    Color(red: c.r, green: c.g, blue: c.b)
                }
                switch k {
                case .leather:
                    RadialGradient(colors: [.clear, .black.opacity(0.4)], center: .center, startRadius: r * 0.15, endRadius: r * 0.75)
                case .brushedMetal:
                    RadialGradient(colors: [.white.opacity(0.3), .clear], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: r * 0.7)
                    RadialGradient(colors: [.clear, .black.opacity(0.22)], center: .center, startRadius: r * 0.3, endRadius: r * 0.8)
                default: EmptyView()
                }
            }
        }
    }

    private var textureScale: CGFloat { screen?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2 }
    private var textureKind: TextureKind? {
        switch choice { case .texture(let k), .split(let k): k; default: nil }
    }
    private var texturePoints: Int { thumbnail ? TextureRenderer.thumbnailPoints : TextureRenderer.tilePoints }
    private var textureKey: String { textureKind.map { "\($0)@\(textureScale)/\(texturePoints)" } ?? "" }

    /// The first render of a tile is slow (cold leather, scale 2): it runs off the main thread, the flat base colour shows meanwhile.
    private func loadTile() async {
        tile = nil // never the old texture under a new one
        guard let kind = textureKind else { return }
        let scale = textureScale, points = texturePoints
        let rendered = await Task.detached(priority: .userInitiated) { TextureRenderer.tile(kind, scale: scale, points: points) }.value
        guard !Task.isCancelled else { return }
        tile = rendered
    }

    private func gradient(_ p: GradientPreset) -> some View {
        LinearGradient(colors: p.colors, startPoint: .topLeading, endPoint: .bottomTrailing).blur(radius: blur, opaque: true)
    }

    private func mesh(_ colors: [Color]) -> some View {
        let animate = !thumbnail && !reduceMotion
        return TimelineView(.animation(paused: !animate || occluded)) { ctx in
            MeshGradient(width: 3, height: 3, points: Self.meshPoints(at: animate ? ctx.date.timeIntervalSinceReferenceDate : 0),
                         colors: colors)
        }
        .blur(radius: blur, opaque: true)
    }

    /// Corners fixed; edge midpoints slide along their edge and the centre drifts, each on its own 20-40 s sine.
    nonisolated static func meshPoints(at t: TimeInterval) -> [SIMD2<Float>] {
        func w(_ period: Double, _ phase: Double, _ amp: Double = 0.12) -> Float { Float(sin(t * 2 * .pi / period + phase) * amp) }
        return [
            [0, 0], [0.5 + w(24, 0), 0], [1, 0],
            [0, 0.5 + w(31, 1)], [0.5 + w(27, 2, 0.15), 0.5 + w(37, 3, 0.15)], [1, 0.5 + w(22, 4)],
            [0, 1], [0.5 + w(35, 5), 1], [1, 1],
        ]
    }

    /// Decodes at most `maxPixel` on the long side, so a 100 MP photo never costs the main thread or memory.
    nonisolated static func loadImage(_ url: URL, maxPixel: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceCreateThumbnailWithTransform: true,
                                     kCGImageSourceShouldCacheImmediately: true, // decode here, off the main thread
                                     kCGImageSourceThumbnailMaxPixelSize: maxPixel]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
    }

    /// Wallpaper only counts if it is a real image file (dynamic and aerial wallpapers are not): else the fallback shows.
    private func wallpaperURL() -> URL? {
        guard let screen, let u = NSWorkspace.shared.desktopImageURL(for: screen),
              BackgroundChoice.imageExtensions.contains(u.pathExtension.lowercased()) else { return nil }
        return u
    }

    private func loadImageIfNeeded() async {
        image = nil
        let px = thumbnail ? 480 : 2880, choice = choice
        // The wallpaper lookup needs the screen (main actor); the folder listing and decode run off-main.
        let wallpaper = choice == .wallpaper ? wallpaperURL() : nil
        let loaded = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            let url: URL? = switch choice {
            case .image(let u): u
            case .folder: choice.resolvedForBreak().imageURL
            default: wallpaper
            }
            return url.flatMap { Self.loadImage($0, maxPixel: px) }
        }.value
        guard !Task.isCancelled else { return }
        image = loaded
    }
}

private extension BackgroundChoice {
    var imageURL: URL? { if case .image(let u) = self { u } else { nil } }
}

/// Reports whether the hosting window is occluded, so animation stops when nothing can see it.
private struct WindowOcclusion: NSViewRepresentable {
    @Binding var occluded: Bool

    final class Tracker: NSView {
        var onChange: (Bool) -> Void = { _ in }
        nonisolated(unsafe) private var observer: NSObjectProtocol?
        override func viewDidMoveToWindow() {
            observer.map(NotificationCenter.default.removeObserver)
            observer = nil
            guard let window else { return }
            observer = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.report() }
            }
            report()
        }
        private func report() { if let window { onChange(!window.occlusionState.contains(.visible)) } }
        deinit { observer.map(NotificationCenter.default.removeObserver) }
    }

    func makeNSView(context: Context) -> Tracker {
        let t = Tracker()
        t.onChange = { v in DispatchQueue.main.async { occluded = v } }
        return t
    }
    func updateNSView(_ nsView: Tracker, context: Context) {}
}
