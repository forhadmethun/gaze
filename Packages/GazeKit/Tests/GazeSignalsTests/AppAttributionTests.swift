import Testing
import GazeCore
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

    @Test func heySiriListenerIsNeverAMeeting() {
        let siri = MicrophoneSignal.User(ids: ["com.apple.CoreSpeech"], name: "corespeechd")
        let zoom = MicrophoneSignal.User(ids: ["us.zoom.xos"], name: "zoom.us")
        #expect(MicrophoneSignal.meetingApps([siri, zoom], ignore: []) == ["zoom.us"])
    }

    @Test func prefixMatchesCarryTheAppsBundleID() {
        func id(_ raw: String, browser: String? = nil, browserID: String? = nil) -> String? {
            AppAttribution.attribute(bundleID: raw, pid: 900, frontmostWebKitBrowser: browser, frontmostWebKitBrowserID: browserID,
                                     parentOf: { _ in 1 }, bundleIDOf: { _ in nil }, nameOf: { _ in nil }).bundleID
        }
        #expect(id("us.zoom.CptHost") == "us.zoom.xos")
        #expect(id("com.google.Chrome.helper.renderer") == "com.google.Chrome")
        #expect(id("com.microsoft.teams2.helper") == "com.microsoft.teams2")
        #expect(id("com.apple.WebKit.GPU") == "com.apple.Safari")
        #expect(id("com.apple.WebKit.GPU", browser: "Orion", browserID: "com.kagi.kagimacOS") == "com.kagi.kagimacOS")
        let zoom = AppAttribution.attribute(bundleID: "us.zoom.CptHost", pid: 900, frontmostWebKitBrowser: nil,
                                            parentOf: { _ in 1 }, bundleIDOf: { _ in nil }, nameOf: { _ in nil })
        let user = MicrophoneSignal.User(ids: ["us.zoom.CptHost", zoom.bundleID!], name: zoom.name)
        #expect(MicrophoneSignal.meetingApps([user], ignore: ["us.zoom.xos"]).isEmpty)
    }
}

@MainActor struct ListenerBookkeepingTests {
    @Test func micStartStopStartDoesNotDoubleRegister() {
        let s = MicrophoneSignal(enabled: { true }, ignore: { [] })
        s.start(); let n = s.listenerCount
        #expect(n >= 2) // process list + default input device on the system object
        s.start(); #expect(s.listenerCount == n)
        s.stop(); #expect(s.listenerCount == 0)
        s.start(); #expect(s.listenerCount == n)
        s.stop(); #expect(s.listenerCount == 0)
    }

    @Test func cameraStartStopStartDoesNotDoubleRegister() {
        let s = CameraSignal(enabled: { true }, ignoreDevices: { [] })
        s.start(); let n = s.listenerCount
        #expect(n >= 1) // device list on the system object
        s.start(); #expect(s.listenerCount == n)
        s.stop(); #expect(s.listenerCount == 0)
        s.start(); #expect(s.listenerCount == n)
        s.stop(); #expect(s.listenerCount == 0)
    }

    @Test func disabledSignalsContributeNothing() {
        let mic = MicrophoneSignal(enabled: { false }, ignore: { [] }), cam = CameraSignal(enabled: { false }, ignoreDevices: { [] })
        mic.start(); cam.start()
        var a = Activity()
        mic.contribute(to: &a); cam.contribute(to: &a)
        #expect(a.hardReasons.isEmpty)
        mic.stop(); cam.stop()
    }
}
