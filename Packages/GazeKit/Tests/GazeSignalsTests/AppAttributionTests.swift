import Testing
@testable import GazeSignals

struct AppAttributionTests {
    @Test func safariHelperMapsToFrontmostWebKitBrowser() {
        #expect(AppAttribution.resolve(bundleID: "com.apple.WebKit.GPU", pid: 900, frontmostWebKitBrowser: "Safari", parentOf: { _ in 1 }, bundleIDOf: { _ in nil }, nameOf: { _ in nil }) == "Safari")
    }

    @Test func webKitHelperWithoutFrontmostBrowserFallsBackToSafari() {
        #expect(AppAttribution.resolve(bundleID: "com.apple.WebKit.WebContent", pid: 900, frontmostWebKitBrowser: nil, parentOf: { _ in 1 }, bundleIDOf: { _ in nil }, nameOf: { _ in nil }) == "Safari")
        #expect(AppAttribution.resolve(bundleID: "com.apple.WebKit.GPU", pid: 900, frontmostWebKitBrowser: "Orion", parentOf: { _ in 1 }, bundleIDOf: { _ in nil }, nameOf: { _ in nil }) == "Orion")
    }

    @Test func chromeHelperByPrefix() {
        #expect(AppAttribution.resolve(bundleID: "com.google.Chrome.helper.renderer", pid: 900, frontmostWebKitBrowser: nil, parentOf: { _ in 1 }, bundleIDOf: { _ in nil }, nameOf: { _ in nil }) == "Google Chrome")
    }

    @Test func zoomByPrefix() {
        #expect(AppAttribution.resolve(bundleID: "us.zoom.CptHost", pid: 900, frontmostWebKitBrowser: nil, parentOf: { _ in 1 }, bundleIDOf: { _ in nil }, nameOf: { _ in nil }) == "zoom.us")
    }

    @Test func teamsByPrefix() {
        #expect(AppAttribution.resolve(bundleID: "com.microsoft.teams2.helper", pid: 900, frontmostWebKitBrowser: nil, parentOf: { _ in 1 }, bundleIDOf: { _ in nil }, nameOf: { _ in nil }) == "Microsoft Teams")
    }

    @Test func unknownHelperWalksParents() {
        let parents: [Int32: Int32] = [900: 800, 800: 1]
        let resolved = AppAttribution.attribute(bundleID: "x.helper", pid: 900, frontmostWebKitBrowser: nil,
                                                parentOf: { parents[$0] }, bundleIDOf: { $0 == 800 ? "com.example.App" : nil },
                                                nameOf: { $0 == "com.example.App" ? "Example" : nil })
        #expect(resolved.name == "Example")
        #expect(resolved.bundleID == "com.example.App")
    }

    @Test func plainAppUsesItsName() {
        #expect(AppAttribution.resolve(bundleID: "com.apple.FaceTime", pid: 900, frontmostWebKitBrowser: nil, parentOf: { _ in 1 }, bundleIDOf: { _ in nil }, nameOf: { $0 == "com.apple.FaceTime" ? "FaceTime" : nil }) == "FaceTime")
    }

    @Test func parentWalkStopsOnCycleAndFallsBackToBundleID() {
        #expect(AppAttribution.resolve(bundleID: "x.daemon", pid: 900, frontmostWebKitBrowser: nil, parentOf: { $0 == 900 ? 800 : 900 }, bundleIDOf: { _ in nil }, nameOf: { _ in nil }) == "x.daemon")
        #expect(AppAttribution.resolve(bundleID: nil, pid: 900, frontmostWebKitBrowser: nil, parentOf: { _ in nil }, bundleIDOf: { _ in nil }, nameOf: { _ in nil }) == "Unknown app")
    }

    @Test func ignoreMatchesRawOrResolvedBundleID() {
        let users = [
            MicrophoneSignal.User(ids: ["com.superduper.superwhisper.helper", "com.superduper.superwhisper"], name: "Superwhisper"),
            MicrophoneSignal.User(ids: ["com.talonvoice.Talon"], name: "Talon"),
            MicrophoneSignal.User(ids: ["us.zoom.CptHost"], name: "zoom.us"),
            MicrophoneSignal.User(ids: [], name: "Microphone"),
        ]
        let ignore = ["com.superduper.superwhisper", "com.talonvoice.Talon"]
        #expect(MicrophoneSignal.meetingApps(users, ignore: ignore) == ["zoom.us", "Microphone"])
        #expect(MicrophoneSignal.meetingApps(users, ignore: []).count == 4)
    }
}
