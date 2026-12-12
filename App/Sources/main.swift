import AppKit

// A second copy must exit before it touches state.json or logs a fake unclean exit.
switch SingleInstance.acquire() {
case .acquired: break
case .alreadyRunning: exit(0)
case .failed: exit(1)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
