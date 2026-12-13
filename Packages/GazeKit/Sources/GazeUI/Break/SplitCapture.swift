import CoreGraphics
import Synchronization

/// Takes one still per display for the split-the-screen break. The App's implementation uses ScreenCaptureKit.
public protocol ScreenCapturing: Sendable {
    /// Must never prompt (the App uses `CGPreflightScreenCaptureAccess`).
    func hasPermission() -> Bool
    func capture(displayID: CGDirectDisplayID) async -> CGImage?
}

/// Captures every display in parallel and returns what arrived by the deadline. A display that failed or hung is
/// missing from the result (it gets the texture). Without permission nothing is captured at all.
public struct SplitCaptureCoordinator: Sendable {
    let capturer: any ScreenCapturing
    let timeout: Duration

    public init(capturer: any ScreenCapturing, timeout: Duration = .seconds(1.5)) {
        self.capturer = capturer; self.timeout = timeout
    }

    public func captures(for displays: [CGDirectDisplayID]) async -> [CGDirectDisplayID: CGImage] {
        guard !displays.isEmpty, capturer.hasPermission() else { return [:] }
        let collector = Collector(expected: displays.count)
        let capturer = capturer, timeout = timeout
        return await withCheckedContinuation { cont in
            collector.start(cont)
            // Unstructured, so a hung capture can never hold this call past the deadline.
            let tasks = displays.map { d in Task { collector.add(d, await capturer.capture(displayID: d)) } }
            Task {
                try? await Task.sleep(for: timeout)
                collector.finish()
                for t in tasks { t.cancel() }
            }
        }
    }
}

/// Resumes the continuation exactly once: when every capture is in, or at the deadline.
private final class Collector: Sendable {
    private struct State {
        var images: [CGDirectDisplayID: CGImage] = [:]
        var pending: Int
        var cont: CheckedContinuation<[CGDirectDisplayID: CGImage], Never>?
    }
    private let state: Mutex<State>

    init(expected: Int) { state = Mutex(State(pending: expected)) }

    func start(_ cont: CheckedContinuation<[CGDirectDisplayID: CGImage], Never>) { state.withLock { $0.cont = cont } }

    func add(_ display: CGDirectDisplayID, _ image: CGImage?) {
        resume { s in
            if let image { s.images[display] = image }
            s.pending -= 1
            return s.pending == 0
        }
    }

    func finish() { resume { _ in true } }

    private func resume(_ update: (inout State) -> Bool) {
        let done: (CheckedContinuation<[CGDirectDisplayID: CGImage], Never>, [CGDirectDisplayID: CGImage])? = state.withLock { s in
            guard s.cont != nil, update(&s), let c = s.cont else { return nil }
            s.cont = nil
            return (c, s.images)
        }
        if let (c, images) = done { c.resume(returning: images) }
    }
}
