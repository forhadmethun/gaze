import AppKit
import GazeUI

/// A non-activating, borderless `.screenSaver` panel that covers one screen. It takes key without activating Gaze.
final class BreakPanel: NSPanel {
    private let model: BreakViewModel

    init(screen: NSScreen, model: BreakViewModel, still: CGImage? = nil) {
        self.model = model
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isOpaque = false
        hasShadow = false
        backgroundColor = .clear
        isReleasedWhenClosed = false
        hidesOnDeactivate = false // ⌘Tab to another app must not hide a break (spec §6.8)
        worksWhenModal = true // Skip and ⎋ keep working while a Settings open/save panel runs modal
        contentView = FirstMouseHostingView(rootView: BreakView(model: model, screen: screen, still: still))
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func keyDown(with event: NSEvent) {
        let mods = event.modifierFlags.intersection([.shift, .control, .option, .command])
        guard let key = BreakView.KeyAction(keyCode: event.keyCode, hasModifiers: !mods.isEmpty) else { return super.keyDown(with: event) }
        // Hardcore (.none) has no buttons, so both keys are swallowed: no beep, no cancelOperation.
        switch BreakView.action(for: key, info: model.info) {
        case .skip: model.onSkip()
        case .endEarly: model.onEndEarly()
        default: break
        }
    }
}
