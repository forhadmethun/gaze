// Throwaway spike: non-activating .screenSaver panel that becomes key. Run: panel [--selftest]
import AppKit

final class SpikePanel: NSPanel {
    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        backgroundColor = NSColor.black.withAlphaComponent(0.85)
        isOpaque = false
        let v = KeyView(frame: frame)
        contentView = v
        initialFirstResponder = v
    }
    override var canBecomeKey: Bool { true }
}

final class KeyView: NSView {
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {
        print("keyCode \(event.keyCode)")
        if event.keyCode == 53 {
            window?.close()
            print("closed; NSApp.isActive=\(NSApp.isActive) front=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil")")
            if !CommandLine.arguments.contains("--selftest") { NSApp.terminate(nil) }
        }
    }
}

func front() -> String { NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil" }

let selftest = CommandLine.arguments.contains("--selftest")
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let panel = SpikePanel(frame: NSScreen.main!.frame)

func show() {
    panel.makeKeyAndOrderFront(nil)
    print("panel shown")
}

if selftest {
    let scratch = "/private/tmp/claude-501/s/756537233905/scratchpad"
    let wasRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.TextEdit").isEmpty
    func cleanup() { // only terminate TextEdit if this run started it
        if !wasRunning { NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.TextEdit").forEach { $0.terminate() } }
    }
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.TextEdit") {
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
        print("before: front=\(front()) wasRunning=\(wasRunning)")
        let locked = (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
        if locked { print("PRECONDITION FAILED: screen locked"); cleanup(); exit(2) }
        if front() != "com.apple.TextEdit" { print("PRECONDITION FAILED: TextEdit not frontmost"); cleanup(); exit(2) }
        show()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            print("isKeyWindow=\(panel.isKeyWindow) NSApp.isActive=\(NSApp.isActive) front=\(front())")
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            p.arguments = ["-x", "\(scratch)/panel-spike.png"]
            try? p.run(); p.waitUntilExit()
            print("screencapture status=\(p.terminationStatus)")
            panel.close()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                print("after close: front=\(front()) NSApp.isActive=\(NSApp.isActive)")
                cleanup()
                exit(0)
            }
        }
    }
} else {
    print("Click into TextEdit and type; panel appears in 5 s. Esc closes.")
    DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
        show()
        print("isKeyWindow=\(panel.isKeyWindow) NSApp.isActive=\(NSApp.isActive)")
    }
}
app.run()
