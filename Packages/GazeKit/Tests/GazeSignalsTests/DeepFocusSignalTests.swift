import GazeCore
import Testing
@testable import GazeSignals

struct DeepFocusSignalTests {
    let apps = [DeepFocusApp(bundleID: "com.apple.dt.Xcode", mode: .foreground),
                DeepFocusApp(bundleID: "com.figma.Desktop", mode: .open),
                DeepFocusApp(bundleID: "com.blender", mode: .foregroundFullscreen)]
    let running = ["com.apple.dt.Xcode": "Xcode", "com.figma.Desktop": "Figma", "com.blender": "Blender"]

    @Test func modes() {
        #expect(DeepFocusSignal.focusApps(apps, running: running, frontmost: "com.apple.dt.Xcode", frontmostFullscreen: false) == ["Xcode", "Figma"])
        #expect(DeepFocusSignal.focusApps(apps, running: running, frontmost: "com.other", frontmostFullscreen: true) == ["Figma"])
        #expect(DeepFocusSignal.focusApps(apps, running: running, frontmost: "com.blender", frontmostFullscreen: false) == ["Figma"])
        #expect(DeepFocusSignal.focusApps(apps, running: running, frontmost: "com.blender", frontmostFullscreen: true) == ["Figma", "Blender"])
        #expect(DeepFocusSignal.focusApps(apps, running: [:], frontmost: nil, frontmostFullscreen: false) == [])
    }
}
