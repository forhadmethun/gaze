import AppKit
import GazeCore
import GazeUI
@preconcurrency import ScreenCaptureKit
import Synchronization

/// One still per display via ScreenCaptureKit, for the split-the-screen break. Make one per break: the shareable
/// content is fetched once and shared by every display's capture.
/// Never prompts: every path checks `CGPreflightScreenCaptureAccess()` before touching ScreenCaptureKit.
final class SCKCapturer: ScreenCapturing {
    private let content = Mutex<Task<SCShareableContent?, Never>?>(nil)

    func hasPermission() -> Bool { CGPreflightScreenCaptureAccess() }

    func capture(displayID: CGDirectDisplayID) async -> CGImage? {
        guard hasPermission() else { return nil } // revoked since the coordinator checked
        let fetch = content.withLock { t in
            if let t { return t }
            let new = Task { try? await SCShareableContent.current }
            t = new
            return new
        }
        guard let content = await fetch.value, let display = content.displays.first(where: { $0.displayID == displayID }) else { return nil }
        let gaze = content.applications.filter { $0.processID == getpid() }
        let filter = SCContentFilter(display: display, excludingApplications: gaze, exceptingWindows: [])
        let config = SCStreamConfiguration()
        config.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
        config.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
        config.showsCursor = false
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }
}

extension NSScreen {
    /// The display's UUID string, the stable id a pinned toast screen is saved under.
    var uuidString: String? {
        guard let id = displayID, let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    /// Where toasts and reminders go: the pinned screen if connected, else the one under the pointer.
    @MainActor static func toastScreen(_ pin: ScreenPin) -> NSScreen? {
        let refs = screens.compactMap { s in s.uuidString.map { ScreenRef(id: $0, frame: s.frame) } }
        let id = pin.resolve(refs, mouse: NSEvent.mouseLocation)?.id
        return screens.first { $0.uuidString == id } ?? main
    }

    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map { CGDirectDisplayID($0.uint32Value) }
    }
}
