import AppKit

// A second copy must exit before it touches state.json or logs a fake unclean exit.
guard SingleInstance.acquire() else { exit(0) }

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
