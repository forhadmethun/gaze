import GazeCore
import SwiftUI

/// The drawn (non-mesh) animated backgrounds: starfield, embers and waves. Each frame is a pure function of time,
/// so nothing is stored between frames. Original designs.
struct AnimatedScene: View {
    let preset: AnimatedPreset
    /// False for thumbnails and Reduce Motion: a still frame.
    let animate: Bool
    /// The window is hidden: stop drawing.
    let paused: Bool

    /// The still frame's time, picked so every scene looks settled (not all particles at their start).
    static let stillTime: TimeInterval = 40

    var body: some View {
        // 30 fps is plenty for slow motion and halves the drawing cost.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animate || paused)) { ctx in
            let t = animate ? ctx.date.timeIntervalSinceReferenceDate : Self.stillTime
            Canvas { g, size in Self.draw(preset, in: &g, size: size, t: t) }
        }
    }

    static func draw(_ preset: AnimatedPreset, in g: inout GraphicsContext, size: CGSize, t: TimeInterval) {
        switch preset {
        case .starfield: starfield(&g, size, t)
        case .embers: embers(&g, size, t)
        case .waves: waves(&g, size, t)
        case .aurora, .nebula, .drift: break // mesh presets are drawn by BackgroundView
        }
    }

    /// A stable pseudo-random value in [0, 1) for particle `i`, property `k` (SplitMix64).
    static func random(_ i: Int, _ k: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: i) &* 0x9E37_79B9_7F4A_7C15 &+ UInt64(truncatingIfNeeded: k) &* 0xBF58_476D_1CE4_E5B9
        x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
        x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
        x ^= x >> 31
        return Double(x >> 11) / Double(1 << 53)
    }

    private static func fract(_ x: Double) -> Double { x - x.rounded(.down) }

    private static func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> Color {
        Color(red: r / 255, green: g / 255, blue: b / 255, opacity: a)
    }

    // MARK: - Starfield: stars drift slowly toward you and twinkle.

    private static func starfield(_ g: inout GraphicsContext, _ size: CGSize, _ t: TimeInterval) {
        let rect = CGRect(origin: .zero, size: size), c = CGPoint(x: size.width / 2, y: size.height / 2)
        let reach = max(size.width, size.height)
        g.fill(Path(rect), with: .radialGradient(Gradient(colors: [rgb(30, 34, 78), rgb(10, 12, 34), rgb(3, 4, 12)]),
                                                 center: c, startRadius: 0, endRadius: reach * 0.75))
        for i in 0..<260 {
            let x0 = random(i, 0) * 2 - 1, y0 = random(i, 1) * 2 - 1
            let z = 0.03 + 0.97 * fract(random(i, 3) - t * (0.012 + random(i, 2) * 0.01)) // 1 far ... 0.03 near, then wraps
            let p = CGPoint(x: c.x + x0 * reach * 0.075 / z, y: c.y + y0 * reach * 0.075 / z)
            guard rect.insetBy(dx: -4, dy: -4).contains(p) else { continue }
            let r = min(2.6, 0.5 / z) * reach / 1440 + 0.4
            let twinkle = 0.75 + 0.25 * sin(t * (1 + random(i, 4) * 2) + Double(i))
            // Fade in from far and out just before the wrap, so no star snaps back to the centre.
            let alpha = min(1, (1 - z) * 2.5, (z - 0.03) / 0.04) * twinkle
            let tint = random(i, 5)
            g.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)),
                   with: .color(rgb(220 + 35 * tint, 230, 255 - 25 * tint, alpha)))
        }
    }

    // MARK: - Embers: warm sparks rise, sway and flicker.

    private static func embers(_ g: inout GraphicsContext, _ size: CGSize, _ t: TimeInterval) {
        let rect = CGRect(origin: .zero, size: size), scale = max(size.width, size.height) / 1440
        g.fill(Path(rect), with: .linearGradient(Gradient(colors: [rgb(16, 6, 16), rgb(54, 16, 22), rgb(118, 38, 18)]),
                                                 startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        let sparks = (0..<90).map { i -> (CGPoint, CGFloat, Color) in
            let rise = fract(random(i, 1) + t * (0.02 + random(i, 2) * 0.03))
            let y = 1.05 - rise * 1.1
            let x = random(i, 0) + sin(t * 0.3 * (0.5 + random(i, 3)) + Double(i)) * 0.03
            let flicker = 0.6 + 0.4 * sin(t * (1.5 + random(i, 6) * 2) + Double(i))
            let alpha = min(1, y * 1.6) * min(1, (1.05 - y) * 6) * flicker // fade in at the bottom, out near the top
            let r = (1.5 + random(i, 4) * 3.5) * scale
            return (CGPoint(x: x * size.width, y: y * size.height), r, rgb(255, 115 + 90 * random(i, 5), 40, max(alpha, 0)))
        }
        // Halo as a radial gradient per spark: a full-screen blur layer every frame is too costly on a 5K display.
        for (p, r, color) in sparks {
            g.fill(Path(ellipseIn: CGRect(x: p.x - 5 * r, y: p.y - 5 * r, width: 10 * r, height: 10 * r)),
                   with: .radialGradient(Gradient(colors: [color.opacity(0.5), color.opacity(0)]), center: p, startRadius: 0, endRadius: 5 * r))
        }
        for (p, r, color) in sparks {
            g.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
        }
    }

    // MARK: - Waves: layered swells roll past, back to front.

    private static func waves(_ g: inout GraphicsContext, _ size: CGSize, _ t: TimeInterval) {
        let (w, h) = (size.width, size.height)
        g.fill(Path(CGRect(origin: .zero, size: size)),
               with: .linearGradient(Gradient(colors: [rgb(8, 22, 48), rgb(18, 62, 100)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))
        for i in 0..<6 {
            let layer = Double(i), base = h * (0.42 + layer * 0.095), amp = h * 0.028 * (1 + layer * 0.25)
            let (k1, k2) = (1.2 + random(i, 0) * 1.2, 2.5 + random(i, 1) * 2)
            let (s1, s2) = (0.18 + random(i, 2) * 0.12, 0.1 + random(i, 3) * 0.1)
            func y(_ x: Double) -> Double {
                let u = x / w * 2 * .pi
                return base + amp * sin(u * k1 + t * s1 + layer) + amp * 0.35 * sin(u * k2 - t * s2 + layer * 2)
            }
            var crest = Path()
            crest.move(to: CGPoint(x: 0, y: y(0)))
            for x in stride(from: 8.0, through: w + 8, by: 8) { crest.addLine(to: CGPoint(x: x, y: y(x))) }
            var fill = crest
            fill.addLine(to: CGPoint(x: w + 8, y: h)); fill.addLine(to: CGPoint(x: 0, y: h)); fill.closeSubpath()
            let mix = layer / 5
            g.fill(fill, with: .color(rgb(40 + 70 * mix, 110 + 100 * mix, 165 + 40 * mix, 0.32 + 0.1 * mix)))
            g.stroke(crest, with: .color(.white.opacity(0.08 + 0.06 * mix)), lineWidth: 1.5)
        }
    }
}
