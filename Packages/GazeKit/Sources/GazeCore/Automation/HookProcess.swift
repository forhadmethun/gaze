import Foundation

/// Spawns one hook in its own process group, drains its output, and kills the whole group on timeout.
public enum HookProcess {
    public struct Result: Sendable { public var pid: Int32; public var status: Int32; public var killed: Bool; public var output: String }
    public struct SpawnError: Error { public var code: Int32 }

    private final class Drain: @unchecked Sendable {
        private let lock = NSLock()
        private var data = Data()
        private var finished = false
        let done = DispatchGroup()
        init() { done.enter() }
        var head: Data { lock.lock(); defer { lock.unlock() }; return data }
        func add(_ chunk: Data) { lock.lock(); if data.count <= HookLimits.logBytes { data.append(chunk.prefix(HookLimits.logBytes + 1 - data.count)) }; lock.unlock() }
        func finish() { lock.lock(); let first = !finished; finished = true; lock.unlock(); if first { done.leave() } }
    }

    private final class Gate: @unchecked Sendable {
        private let lock = NSLock()
        private var fired = false, cancelled = false
        func fire() -> Bool { lock.lock(); defer { lock.unlock() }; if cancelled { return false }; fired = true; return true }
        /// True if the killer had not started (and now never will).
        func cancel() -> Bool { lock.lock(); defer { lock.unlock() }; if fired { return false }; cancelled = true; return true }
    }

    public static func run(executable: String, arguments: [String], environment: [String: String],
                           timeout: TimeInterval = HookLimits.timeout, killGrace: TimeInterval = HookLimits.killGrace,
                           drainGrace: TimeInterval = 1) throws -> Result {
        var fds: [Int32] = [0, 0]
        guard pipe(&fds) == 0 else { throw SpawnError(code: errno) }
        let (readFD, writeFD) = (fds[0], fds[1])
        // Neither end may leak into this child (CLOEXEC_DEFAULT below) or into a concurrent hook's child.
        _ = fcntl(readFD, F_SETFD, FD_CLOEXEC); _ = fcntl(writeFD, F_SETFD, FD_CLOEXEC)
        var actions: posix_spawn_file_actions_t? = nil
        posix_spawn_file_actions_init(&actions)
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&actions, writeFD, 1)
        posix_spawn_file_actions_adddup2(&actions, writeFD, 2)
        posix_spawn_file_actions_addclose(&actions, readFD)
        posix_spawn_file_actions_addclose(&actions, writeFD)
        var attr: posix_spawnattr_t? = nil
        posix_spawnattr_init(&attr)
        // The app ignores SIGTERM (it handles it with a dispatch source), and ignored signals survive exec: reset them for the child.
        var allSignals = sigset_t(), noSignals = sigset_t()
        sigfillset(&allSignals); sigemptyset(&noSignals)
        posix_spawnattr_setsigdefault(&attr, &allSignals)
        posix_spawnattr_setsigmask(&attr, &noSignals)
        posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_CLOEXEC_DEFAULT))
        posix_spawnattr_setpgroup(&attr, 0) // the child leads a new group: pgid == pid
        defer { posix_spawn_file_actions_destroy(&actions); posix_spawnattr_destroy(&attr) }

        let argv = ([executable] + arguments).map { strdup($0) } + [nil]
        let envp = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { argv.forEach { free($0) }; envp.forEach { free($0) } }
        var pid: pid_t = 0
        let rc = posix_spawn(&pid, executable, &actions, &attr, argv, envp)
        close(writeFD) // the child holds its own copy
        guard rc == 0 else { close(readFD); throw SpawnError(code: rc) }

        // Drain on a dispatch source so the read end can be closed even if a stray process still holds the pipe.
        let drain = Drain()
        _ = fcntl(readFD, F_SETFL, fcntl(readFD, F_GETFL) | O_NONBLOCK)
        let source = DispatchSource.makeReadSource(fileDescriptor: readFD, queue: DispatchQueue(label: "gaze.hook.drain"))
        source.setEventHandler {
            var buf = [UInt8](repeating: 0, count: 65536)
            let n = read(readFD, &buf, buf.count)
            if n > 0 { drain.add(Data(buf[0..<n])) } else if n == 0 || errno != EAGAIN { drain.finish() }
        }
        source.setCancelHandler { close(readFD) }
        source.resume()

        let gate = Gate()
        let killer = DispatchWorkItem {
            // Exited by itself just as the timer fired (zombie, not yet reaped): nothing to kill, not "killed".
            var info = siginfo_t()
            if waitid(P_PID, id_t(pid), &info, WEXITED | WNOHANG | WNOWAIT) == 0, info.si_pid != 0 { return }
            guard gate.fire() else { return }
            killpg(pid, SIGTERM)
            Thread.sleep(forTimeInterval: killGrace)
            killpg(pid, SIGKILL)
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
        var status: Int32 = 0
        while waitpid(pid, &status, 0) == -1 && errno == EINTR {}
        let fired = !gate.cancel()
        if fired { killer.wait() }
        let killed = fired // let the SIGKILL step finish: descendants that ignored SIGTERM die too
        _ = drain.done.wait(timeout: .now() + drainGrace)
        source.cancel()
        let code: Int32 = (status & 0x7f) == 0 ? (status >> 8) & 0xff : 128 + (status & 0x7f)
        return Result(pid: pid, status: code, killed: killed, output: HookLimits.truncate(drain.head))
    }
}
