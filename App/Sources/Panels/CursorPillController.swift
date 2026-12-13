import AppKit
import GazeCore
import GazeUI
import SwiftUI

/// "Short break in 3" / "Finishing up…" next to the pointer. Click-through; mouse monitors live only while shown.
@MainActor final class CursorPillController {
    private let model = CursorPillModel()
    private lazy var hosting = NSHostingView(rootView: CursorPillView(model: model))
    private lazy var panel: NSPanel = {
        let p = makeOverlayPanel(content: hosting)
        p.ignoresMouseEvents = true
        return p
    }()
    private var monitors: [Any] = []

    /// `count` nil shows "Finishing up…".
    func show(kind: BreakKind, count: Int?) {
        let resize = !panel.isVisible || (model.count == nil) != (count == nil)
        model.kind = kind
        model.count = count
        if resize {
            hosting.layoutSubtreeIfNeeded()
            panel.setContentSize(hosting.fittingSize)
        }
        follow()
        panel.orderFrontRegardless()
        guard monitors.isEmpty else { return }
        // The global monitor sees moves over other apps (no permission needed); the local one, moves over Gaze's own windows.
        if let g = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.follow() }
        }) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved, handler: { [weak self] e in
            self?.follow()
            return e
        }) { monitors.append(l) }
    }

    func hide() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        if panel.isVisible { panel.orderOut(nil) }
    }

    private func follow() {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main else { return }
        panel.setFrameOrigin(CursorPillView.origin(mouse: mouse, size: panel.frame.size, screen: screen.visibleFrame))
    }
}
