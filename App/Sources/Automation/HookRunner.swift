import Foundation
import GazeCore
import os

/// Runs automation hooks off the main thread. Never blocks the caller; at most `HookLimits.maxConcurrent` run at once, extra runs are dropped and logged.
final class HookRunner: Sendable {
    private static let log = Logger(category: "hooks")
    private let running = OSAllocatedUnfairLock(initialState: 0)

    func fire(_ events: [HookEvent], hooks: [Hook]) {
        for e in events {
            for h in hooks where h.enabled && h.trigger == e.trigger {
                guard !h.action.isBlank else { Self.log.debug("hook \(h.id.uuidString, privacy: .public) skipped: blank action"); continue }
                run(h, event: e)
            }
        }
    }

    func run(_ hook: Hook, event: HookEvent) {
        let admitted = running.withLock { n in n < HookLimits.maxConcurrent ? { n += 1; return true }() : false }
        guard admitted else {
            Self.log.error("hook dropped, \(HookLimits.maxConcurrent) already running: \(event.trigger.rawValue, privacy: .public)")
            return
        }
        DispatchQueue.global(qos: .utility).async { [self] in
            execute(hook, event: event)
            running.withLock { $0 -= 1 }
        }
    }

    private func execute(_ hook: Hook, event: HookEvent) {
        let input = FileManager.default.temporaryDirectory.appending(path: "gaze-hook-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: input) }
        if case .shortcut = hook.action {
            do { try JSONSerialization.data(withJSONObject: hookEnvironment(event), options: .sortedKeys).write(to: input) }
            catch { Self.log.error("hook input file failed: \(error, privacy: .public)"); return }
        }
        let (exe, args) = hookInvocation(hook.action, inputFile: input)
        let env = ProcessInfo.processInfo.environment.merging(hookEnvironment(event)) { $1 }
        do {
            let r = try HookProcess.run(executable: exe, arguments: args, environment: env)
            if r.killed { Self.log.error("hook killed after \(Int(HookLimits.timeout)) s: \(event.trigger.rawValue, privacy: .public)") }
            Self.log.info("hook ended \(event.trigger.rawValue, privacy: .public) \(hook.id.uuidString, privacy: .public) status \(r.status) killed \(r.killed): \(r.output, privacy: .private)")
        } catch {
            Self.log.error("hook failed to start: \(error, privacy: .public)")
        }
    }
}
