import CoreGraphics
import Testing
@testable import GazeSignals

struct FullscreenSignalTests {
    private func window(pid: pid_t, layer: Int, _ rect: CGRect) -> [String: Any] {
        [kCGWindowOwnerPID as String: pid, kCGWindowLayer as String: layer, kCGWindowBounds as String: rect.dictionaryRepresentation]
    }

    @Test func usesOnlyTheFrontmostLayerZeroWindowOfThePID() {
        let small = CGRect(x: 100, y: 100, width: 800, height: 600), full = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let list = [window(pid: 9, layer: 0, full),     // another app
                    window(pid: 5, layer: 25, full),    // the pid's status-level window
                    window(pid: 5, layer: 0, small),    // front window: this one counts
                    window(pid: 5, layer: 0, full)]     // fullscreen window behind it
        #expect(FullscreenSignal.frontWindowBounds(list, pid: 5) == small)
        #expect(FullscreenSignal.frontWindowBounds(list, pid: 7) == nil)
    }
}
