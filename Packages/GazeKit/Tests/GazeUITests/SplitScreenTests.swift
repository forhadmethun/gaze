import CoreGraphics
import Foundation
import GazeCore
@testable import GazeUI
import Synchronization
import SwiftUI
import Testing

/// Counts calls. `hung` displays never return and ignore cancellation, like a stuck capture.
final class FakeCapturer: ScreenCapturing {
    let permission: Bool
    let delay: Duration
    let hung: Set<CGDirectDisplayID>
    let calls = Mutex(0)
    /// Start and end of every finished capture, to prove they overlapped.
    let spans = Mutex<[(start: ContinuousClock.Instant, end: ContinuousClock.Instant)]>([])

    init(permission: Bool = true, delay: Duration = .zero, hung: Set<CGDirectDisplayID> = []) {
        self.permission = permission; self.delay = delay; self.hung = hung
    }

    func hasPermission() -> Bool { permission }

    func capture(displayID: CGDirectDisplayID) async -> CGImage? {
        calls.withLock { $0 += 1 }
        let start = ContinuousClock.now
        if hung.contains(displayID) {
            await withTaskCancellationHandler { try? await Task.sleep(for: .seconds(60)) } onCancel: {}
            return nil
        }
        try? await Task.sleep(for: delay)
        spans.withLock { $0.append((start, .now)) }
        return SplitScreenTests.image(SplitScreenTests.red)
    }
}

@MainActor struct SplitScreenTests {
    nonisolated static let red = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
    nonisolated static func image(_ color: CGColor, width: Int = 200, height: Int = 100) -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(color)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()!
    }

    @Test nonisolated func splitWithoutPermissionNeverCaptures() async {
        let fake = FakeCapturer(permission: false)
        let result = await SplitCaptureCoordinator(capturer: fake).captures(for: [1, 2])
        #expect(result.isEmpty)
        #expect(fake.calls.withLock { $0 } == 0)
    }

    @Test nonisolated func hungCaptureFallsBackAfterTimeout() async {
        let fake = FakeCapturer(hung: [2])
        let t = ContinuousClock.now
        let result = await SplitCaptureCoordinator(capturer: fake, timeout: .seconds(0.2)).captures(for: [1, 2])
        // 0.5 s alone; the margin absorbs a loaded parallel test run. A hang would take 60 s.
        #expect(ContinuousClock.now - t < .seconds(1))
        #expect(Set(result.keys) == [1])
    }

    @Test nonisolated func capturesAllDisplaysInParallel() async {
        let fake = FakeCapturer(delay: .seconds(0.3))
        let result = await SplitCaptureCoordinator(capturer: fake, timeout: .seconds(1)).captures(for: [1, 2])
        #expect(Set(result.keys) == [1, 2])
        // Load-independent proof of parallel: the second capture started before the first one finished.
        let spans = fake.spans.withLock { $0 }
        #expect(spans.count == 2 && spans.map(\.start).max()! < spans.map(\.end).min()!)
    }

    @Test(arguments: [true, false], [true, false])
    func splitViewRendersOpenAndClosed(open: Bool, reduceMotion: Bool) {
        let view = SplitScreenView(still: Self.image(Self.red), open: open, reduceMotion: reduceMotion) { Color.blue }
        #expect(ImageRenderer(content: view.frame(width: 200, height: 100)).cgImage != nil)
    }

    /// With the halves closed ("Welcome back") the still covers the whole screen, and the message stack must draw on top.
    /// The pills and the emergency target are overlays on the whole ZStack, so they sit above it by construction
    /// (ImageRenderer does not draw Buttons, so they cannot be sampled here).
    @Test func controlsStayAboveSplit() throws {
        let info = BreakInfo(kind: .short, total: 20, remaining: 0, skip: .anytime, endEarlyAt: nil, snoozable: false)
        let model = BreakViewModel(info: info, headline: "Rest", idea: nil, snoozeOptions: [])
        model.appearance.background = .split(.linen)
        model.welcomeBack = true
        let w = 800, h = 800
        let view = BreakView(model: model, still: Self.image(Self.red, width: w, height: h))
            .frame(width: CGFloat(w), height: CGFloat(h)).environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let img = try #require(renderer.cgImage)
        // Redraw into a known RGBA layout; row 0 in memory is the top of the view.
        let ctx = CGContext(data: nil, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: img.width * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
        let px = ctx.data!.assumingMemoryBound(to: UInt8.self)
        func isRed(_ x: Int, _ y: Int) -> Bool { let i = (y * img.width + x) * 4; return px[i] > 200 && px[i + 1] < 60 && px[i + 2] < 60 }
        var middle = 0, edges = 0
        for y in 0..<img.height { for x in 0..<img.width where !isRed(x, y) {
            if abs(y - img.height / 2) < img.height / 10 { middle += 1 } else if y < img.height / 4 || y > img.height * 3 / 4, x > 60 { edges += 1 }
        } }
        #expect(edges == 0, "the closed still covers the screen")
        #expect(middle > 200, "Welcome back draws above the still")
    }
}
