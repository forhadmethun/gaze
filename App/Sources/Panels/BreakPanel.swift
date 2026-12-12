import AppKit
import GazeUI

/// A non-activating, borderless `.screenSaver` panel that covers one screen. It takes key without activating Gaze.
final class BreakPanel: NSPanel {
    private let model: BreakViewModel

    init(screen: NSScreen, model: BreakViewModel) {
        self.model = model
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isOpaque = false
        hasShadow = false
        backgroundColor = .clear
        isReleasedWhenClosed = false
        contentView = FirstMouseHostingView(rootView: BreakView(model: model))
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        let buttons = BreakView.visibleButtons(for: model.info) // empty for SkipPolicy.none, so Hardcore ignores both keys
        switch event.keyCode {
        case 53: if buttons.contains(.skip) { model.onSkip() } // ⎋; swallowed otherwise (no beep, no cancelOperation)
        case 36, 76: if buttons.contains(.endEarly) { model.onEndEarly() } // ⏎, keypad enter
        default: super.keyDown(with: event)
        }
    }
}
