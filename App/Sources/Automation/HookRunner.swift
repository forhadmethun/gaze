import Foundation
import GazeCore
import os

/// Runs automation hooks off the main thread. Never blocks the caller; at most `HookLimits.maxConcurrent` run at once, extra runs are dropped and logged.
final class HookRunner: Sendable {
    private static let log = Logger(category: "hooks")
    private let running = OSAllocatedUnfairLock(initialState: 0)

    func fire(_ events: [HookEvent], hooks: [Hook]) {
        for e in events { for h in hooks where h.enabled && h.trigger == e.trigger { run(h, event: e) } }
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
        let env = hookEnvironment(event)
        let input = FileManager.default.temporaryDirectory.appending(path: "gaze-hook-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: input) }
        if case .shortcut = hook.action {
            do { try JSONSerialization.data(withJSONObject: env, options: .sortedKeys).write(to: input) }
            catch { Self.log.error("hook input file failed: \(error, privacy: .public)"); return }
        }
        let (exe, args) = hookInvocation(hook.action, inputFile: input)
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(filePath: exe)
        p.arguments = args
        p.environment = ProcessInfo.processInfo.environment.merging(env) { $1 }
        p.standardOutput = pipe; p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch {
            Self.log.error("hook failed to start: \(error, privacy: .public)")
            return
        }
        Self.log.info("hook started \(event.trigger.rawValue, privacy: .public) pid \(p.processIdentifier)")
        try? pipe.fileHandleForWriting.close() // the child holds its own copy; ours would keep EOF from arriving

        // Drain to EOF on its own thread so a chatty command never blocks on a full pipe; keep only the first 4 KB.
        let drained = DispatchGroup()
        let head = OSAllocatedUnfairLock(initialState: Data())
        drained.enter()
        DispatchQueue.global(qos: .utility).async {
            let h = pipe.fileHandleForReading
            while case let chunk = h.availableData, !chunk.isEmpty {
                head.withLock { if $0.count <= HookLimits.logBytes { $0.append(chunk.prefix(HookLimits.logBytes + 1 - $0.count)) } }
            }
            drained.leave()
        }

        let killed = OSAllocatedUnfairLock(initialState: false)
        let pid = p.processIdentifier
        let timer = DispatchWorkItem {
            guard p.isRunning else { return }
            killed.withLock { $0 = true }
            Self.log.error("hook killed after \(Int(HookLimits.timeout)) s: \(event.trigger.rawValue, privacy: .public)")
            p.terminate()
            DispatchQueue.global().asyncAfter(deadline: .now() + HookLimits.killGrace) { if p.isRunning { kill(pid, SIGKILL) } }
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + HookLimits.timeout, execute: timer)
        p.waitUntilExit()
        timer.cancel()
        // A grandchild can keep the pipe open past its parent; don't wait for it for long.
        _ = drained.wait(timeout: .now() + 1)
        let out = HookLimits.truncate(head.withLock { $0 })
        Self.log.info("hook ended \(event.trigger.rawValue, privacy: .public) status \(p.terminationStatus) killed \(killed.withLock { $0 }): \(out, privacy: .public)")
    }
}
