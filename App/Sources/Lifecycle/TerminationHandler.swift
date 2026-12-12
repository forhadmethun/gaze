import Foundation

/// SIGTERM (`killall`, logout) becomes a clean exit instead of a crash.
@MainActor enum TerminationHandler {
    private static var source: DispatchSourceSignal?

    static func install(onTerminate: @escaping @MainActor () -> Void) {
        signal(SIGTERM, SIG_IGN) // the dispatch source sees the signal only once the default action is off
        let s = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        s.setEventHandler {
            MainActor.assumeIsolated { onTerminate() }
            exit(0)
        }
        s.resume()
        source = s
    }
}
