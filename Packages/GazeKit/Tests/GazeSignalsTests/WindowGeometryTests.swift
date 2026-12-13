import CoreGraphics
import Testing
@testable import GazeSignals

struct WindowGeometryTests {
    @Test func notchFullscreenCoversScreen() {
        // 3024×1964 pt display; fullscreen app sits below a 38 pt notch. CG origin is top-left.
        #expect(WindowGeometry.coversScreen(windowCG: CGRect(x: 0, y: 38, width: 1512, height: 944), screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeAreaTop: 38, primaryScreenHeight: 982))
    }

    @Test func fullFrameWindowCoversNotchedScreen() {
        #expect(WindowGeometry.coversScreen(windowCG: CGRect(x: 0, y: 0, width: 1512, height: 982), screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeAreaTop: 38, primaryScreenHeight: 982))
    }

    @Test func normalWindowDoesNotCover() {
        #expect(!WindowGeometry.coversScreen(windowCG: CGRect(x: 100, y: 100, width: 800, height: 600), screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982), safeAreaTop: 38, primaryScreenHeight: 982))
    }

    @Test func secondaryScreenCoordinatesFlip() {
        #expect(WindowGeometry.coversScreen(windowCG: CGRect(x: 1512, y: 102, width: 1920, height: 1080), screenFrame: CGRect(x: 1512, y: -200, width: 1920, height: 1080), safeAreaTop: 0, primaryScreenHeight: 982))
        // Same size, but on the primary screen's coordinates: not this screen.
        #expect(!WindowGeometry.coversScreen(windowCG: CGRect(x: 1512, y: 0, width: 1920, height: 1080), screenFrame: CGRect(x: 1512, y: -200, width: 1920, height: 1080), safeAreaTop: 0, primaryScreenHeight: 982))
    }
}
