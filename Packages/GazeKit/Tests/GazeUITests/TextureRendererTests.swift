import CoreGraphics
import Foundation
import GazeCore
@testable import GazeUI
import Testing

@Suite(.serialized) struct TextureRendererTests { // the eviction test must not evict another test's tile
    nonisolated static func bytes(_ i: CGImage) -> Data { i.dataProvider?.data as Data? ?? Data() }

    @Test func textureTileIsDeterministicAndSized() {
        #expect(Self.bytes(TextureRenderer.render(.linen, scale: 2)) == Self.bytes(TextureRenderer.render(.linen, scale: 2)))
        let a = TextureRenderer.tile(.linen, scale: 2)
        #expect(a.width == 1024 && a.height == 1024)
        #expect(TextureRenderer.tile(.linen, scale: 2) === a) // second call is the cached image
    }

    @Test func cacheKeepsAtMostThreeTiles() {
        for s in 1...6 { _ = TextureRenderer.tile(.linen, scale: CGFloat(s) / 16) }
        #expect(TextureRenderer.cache.withLock { $0.count } <= 3)
    }

    @Test func thumbnailTileIsSmall() {
        let t = TextureRenderer.tile(.leather(.tan), scale: 2, points: TextureRenderer.thumbnailPoints)
        #expect(t.width == 256 && t.height == 256)
    }

    @Test func textureKindsDiffer() {
        let kinds = TextureKind.gallery + [.leather(.navy)]
        let hashes = kinds.map { Self.bytes(TextureRenderer.render($0, scale: 1)).hashValue }
        #expect(Set(hashes).count == kinds.count)
    }

    @Test func textureRenderIsFastEnough() {
        // Uncached, at scale 2: the slowest kind must stay under the limit.
        let times = (TextureKind.gallery + [.leather(.tan)]).map { k in
            let t = Date()
            _ = TextureRenderer.render(k, scale: 2)
            return (k, Date().timeIntervalSince(t))
        }
        let slowest = times.max { $0.1 < $1.1 }!
        #expect(slowest.1 < 1.0, "\(slowest.0) took \(slowest.1) s")
    }

    @Test func tilesWrapSeamlessly() {
        // Neighbouring pixels across the wrap edge differ about as much as inside the tile (no hard seam).
        for k in TextureKind.gallery {
            let i = TextureRenderer.render(k, scale: 1), d = Self.bytes(i), w = i.width, h = i.height, bpr = i.bytesPerRow
            func lum(_ x: Int, _ y: Int) -> Double { Double(d[y * bpr + x * 4]) + Double(d[y * bpr + x * 4 + 1]) + Double(d[y * bpr + x * 4 + 2]) }
            var edge = 0.0, inner = 0.0
            for y in 0..<h { edge += abs(lum(0, y) - lum(w - 1, y)); inner += abs(lum(w / 2, y) - lum(w / 2 - 1, y)) }
            #expect(edge <= inner * 1.5, "\(k) seam")
        }
    }
}
