import AppKit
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
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map { CGDirectDisplayID($0.uint32Value) }
    }
}
