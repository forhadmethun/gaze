import CoreGraphics
import Foundation
import GazeCore
import Synchronization

/// Procedural, seamless 512 pt textures drawn on the CPU (no Metal toolchain here). Fixed seeds: same bytes every run.
/// Low-frequency effects (leather shading, metal sheen) are not in the tile: `BackgroundView` lays them over the screen.
public enum TextureRenderer {
    public static let tilePoints = 512
    /// Gallery thumbnails: the top-left corner of the pattern, at full detail.
    public static let thumbnailPoints = 128
    /// Least recently used first. A 2x full tile is 4 MB: keep only a few.
    static let cache = Mutex<[(key: String, image: CGImage)]>([])
    static let cacheLimit = 3

    /// Cached tile of `points * scale` pixels square.
    public static func tile(_ kind: TextureKind, scale: CGFloat, points: Int = tilePoints) -> CGImage {
        let key = "\(kind)@\(scale)/\(points)"
        let hit = cache.withLock { c -> CGImage? in
            guard let i = c.firstIndex(where: { $0.key == key }) else { return nil }
            let e = c.remove(at: i); c.append(e)
            return e.image
        }
        if let hit { return hit }
        let img = render(kind, scale: scale, points: points)
        cache.withLock { c in
            c.removeAll { $0.key == key }
            c.append((key, img))
            c.removeFirst(max(0, c.count - cacheLimit))
        }
        return img
    }

    /// Renders and caches off the main thread, so a first use never stalls the UI.
    public static func prewarm(_ kind: TextureKind, scale: CGFloat) {
        Task.detached(priority: .utility) { _ = tile(kind, scale: scale) }
    }

    /// Flat colour shown until the tile is ready.
    static func baseColor(_ kind: TextureKind) -> (r: Double, g: Double, b: Double) {
        let c: (Float, Float, Float) = switch kind {
        case .linen: (214, 206, 190)
        case .cuttingMat: (30, 88, 66)
        case .leather(let l): l.base
        case .brushedMetal: (146, 150, 156)
        }
        return (Double(c.0) / 255, Double(c.1) / 255, Double(c.2) / 255)
    }

    @_optimize(speed) static func render(_ kind: TextureKind, scale: CGFloat, points: Int = tilePoints) -> CGImage {
        let px = Int((CGFloat(points) * scale).rounded()), inv = 1 / Float(scale)
        let painter = Painter(kind)
        var buf = [UInt8](repeating: 255, count: px * px * 4)
        painter.pts.withUnsafeBufferPointer { pts in buf.withUnsafeMutableBufferPointer { b in
            for y in 0..<px {
                let v = (Float(y) + 0.5) * inv
                for x in 0..<px {
                    let c = painter.color(u: (Float(x) + 0.5) * inv, v: v, pts: pts)
                    let o = (y * px + x) * 4
                    b[o] = UInt8(max(0, min(255, c.x))); b[o + 1] = UInt8(max(0, min(255, c.y))); b[o + 2] = UInt8(max(0, min(255, c.z)))
                }
            }
        } }
        return buf.withUnsafeMutableBytes { // makeImage copies the bytes while the pointer is still valid
            CGContext(data: $0.baseAddress, width: px, height: px, bitsPerComponent: 8, bytesPerRow: px * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
        }
    }

    /// Per-kind lookup tables built once from the kind's fixed seed, then a pure per-pixel colour function.
    private struct Painter {
        let kind: TextureKind
        let noise: Noise
        var rows: [Float] = [], cols: [Float] = [], pts: [Float] = []
        static let cells = 64

        init(_ kind: TextureKind) {
            self.kind = kind
            var rng = XorShift64(seed: Self.seed(kind))
            noise = Noise(&rng)
            switch kind {
            case .linen: // a random brightness per thread
                rows = (0..<256).map { _ in 0.86 + 0.14 * rng.nextFloat() }; cols = (0..<256).map { _ in 0.86 + 0.14 * rng.nextFloat() }
            case .leather: pts = (0..<Self.cells * Self.cells * 3).map { _ in rng.nextFloat() }
            default: break
            }
        }

        private static func seed(_ kind: TextureKind) -> UInt64 {
            switch kind {
            case .linen: 0x4C49_4E45_4E01
            case .cuttingMat: 0x4D41_5402
            case .leather: 0x4C45_4154_4803
            case .brushedMetal: 0x4D45_5441_4C04
            }
        }

        @_optimize(speed) func color(u: Float, v: Float, pts: UnsafeBufferPointer<Float>) -> (x: Float, y: Float, z: Float) {
            switch kind {
            case .linen:
                // Woven 2 pt cells (256 across the tile): over/under checker.
                let cx = Int(u / 2), cy = Int(v / 2), fx = u / 2 - Float(cx), fy = v / 2 - Float(cy)
                let thread = (cx + cy) & 1 == 0 ? rows[cy & 255] * (0.84 + 0.16 * sinf(fy * .pi)) : cols[cx & 255] * (0.84 + 0.16 * sinf(fx * .pi))
                let k = thread * (0.96 + 0.08 * noise.sample(u / 512, v / 512, 128, 128, 1))
                return (236 * k, 228 * k, 210 * k)
            case .cuttingMat:
                let n = 0.97 + 0.06 * noise.sample(u / 512, v / 512, 128, 128, 2)
                var (r, g, b) = (30 * n, 88 * n, 66 * n)
                let mu = u.truncatingRemainder(dividingBy: 32), mv = v.truncatingRemainder(dividingBy: 32)
                let major = u.truncatingRemainder(dividingBy: 128) < 2 || v.truncatingRemainder(dividingBy: 128) < 2
                // Ticks every 8 pt along the minor lines.
                let tick = (mv < 4 && u.truncatingRemainder(dividingBy: 8) < 1) || (mu < 4 && v.truncatingRemainder(dividingBy: 8) < 1)
                let a: Float = major ? 0.55 : (mu < 1 || mv < 1) ? 0.28 : tick ? 0.18 : 0
                r += (225 - r) * a; g += (240 - g) * a; b += (225 - b) * a
                return (r, g, b)
            case .leather(let color):
                let cx = Int(u / 8), cy = Int(v / 8)
                var f1 = Float.infinity, f2 = Float.infinity, tone: Float = 0
                var n = 0
                while n < 9 {
                    let nx = cx + n % 3 - 1, ny = cy + n / 3 - 1, i = (((ny & 63) << 6) | (nx & 63)) * 3 // 64 cells: wrap with a mask
                    let ex = (Float(nx) + 0.15 + 0.7 * pts[i]) * 8 - u, ey = (Float(ny) + 0.15 + 0.7 * pts[i + 1]) * 8 - v
                    let d = ex * ex + ey * ey // squared: only ordered here, rooted below
                    if d < f1 { f2 = f1; f1 = d; tone = pts[i + 2] } else if d < f2 { f2 = d }
                    n += 1
                }
                let t = min(1, max(0, (f2.squareRoot() - f1.squareRoot()) / 3.0)), crease = t * t * (3 - 2 * t) // 0 in the creases
                let s = (0.70 + 0.30 * crease) * (0.94 + 0.12 * tone) * (0.96 + 0.08 * noise.sample(u / 512, v / 512, 128, 128, 3))
                let base = color.base
                return (base.0 * s, base.1 * s, base.2 * s)
            case .brushedMetal:
                let x = u / 512, y = v / 512
                let s = 0.80 + 0.10 * noise.sample(x, y, 6, 256, 4) + 0.07 * noise.sample(x, y, 24, 256, 5)
                      + 0.05 * noise.sample(x, y, 3, 128, 6) + 0.03 * noise.sample(x, y, 128, 256, 7) - 0.12
                return (178 * s, 182 * s, 188 * s)
            }
        }
    }
}

extension LeatherColor {
    fileprivate var base: (Float, Float, Float) {
        switch self {
        case .tan: (178, 128, 82)
        case .oxblood: (110, 28, 36)
        case .navy: (34, 52, 98)
        case .forest: (34, 82, 56)
        case .charcoal: (62, 62, 68)
        }
    }
}

struct XorShift64 {
    var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed }
    mutating func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state }
    mutating func nextFloat() -> Float { Float(next() >> 40) / Float(1 << 24) }
}

/// A 256² value-noise lattice. Sampling wraps at the tile edge for any frequency up to 256 cells, so tiles repeat seamlessly.
struct Noise {
    let grid: [Float]
    init(_ rng: inout XorShift64) { grid = (0..<256 * 256).map { _ in rng.nextFloat() } }

    /// `u`, `v` in 0...1 across the tile; `fx`, `fy` lattice cells across it; `octave` shifts the lattice so octaves don't correlate.
    @_optimize(speed) func sample(_ u: Float, _ v: Float, _ fx: Int, _ fy: Int, _ octave: Int) -> Float {
        let gx = u * Float(fx), gy = v * Float(fy)
        let x0 = Int(gx), y0 = Int(gy), tx = gx - Float(x0), ty = gy - Float(y0)
        let sx = tx * tx * (3 - 2 * tx), sy = ty * ty * (3 - 2 * ty), o = octave * 37
        func at(_ x: Int, _ y: Int) -> Float { grid[(((y % fy) + o) & 255) * 256 + (((x % fx) + o * 3) & 255)] }
        let top = at(x0, y0) + (at(x0 + 1, y0) - at(x0, y0)) * sx
        let bot = at(x0, y0 + 1) + (at(x0 + 1, y0 + 1) - at(x0, y0 + 1)) * sx
        return top + (bot - top) * sy // 0...1
    }
}
