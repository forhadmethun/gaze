import AppKit
import GazeUI

/// A non-activating, borderless panel at `.statusBar` level, built the same way for the toast and the cursor pill.
/// Shows over fullscreen Spaces and never takes focus from the user's app.
@MainActor func makeOverlayPanel(content: NSView) -> NSPanel {
    let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    p.level = .statusBar
    p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    p.isOpaque = false
    p.hasShadow = false
    p.backgroundColor = .clear
    p.hidesOnDeactivate = false
    p.worksWhenModal = true // toast buttons keep working while a Settings open/save panel runs modal
    p.becomesKeyOnlyIfNeeded = true
    p.isReleasedWhenClosed = false
    p.contentView = content
    return p
}

/// The heads-up toast, its compact pill and the overtime pill: top-right of the pointer's screen, 16 pt under the menu bar.
@MainActor final class ToastPanelController {
    let model = ToastModel()
    private lazy var hosting = FirstMouseHostingView(rootView: ToastView(model: model))
    private lazy var panel: NSPanel = {
        let p = makeOverlayPanel(content: hosting)
        p.acceptsMouseMovedEvents = true // the cursor pill's local monitor sees moves over the toast
        return p
    }()
    private var shownMode: ToastMode = .hidden

    /// Call after changing `model`. Re-sizes and re-places only when the mode changes; the countdown updates itself.
    func refresh() {
        guard model.mode != shownMode else { return }
        shownMode = model.mode
        guard model.mode != .hidden else { return panel.orderOut(nil) }
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize
        let inset: CGFloat = 16
        panel.setFrame(NSRect(x: area.maxX - inset - size.width, y: area.maxY - inset - size.height,
                              width: size.width, height: size.height), display: true)
        panel.orderFrontRegardless() // never makeKey: the user's app keeps focus
    }
}
