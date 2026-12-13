import Foundation
import Testing
@testable import GazeCore

private let info = BreakInfo(kind: .short, total: 20, remaining: 20, skip: .anytime, endEarlyAt: nil, snoozable: true)

@Test func startBreakMapsToBreakStart() {
    let e = hookEvents(for: [.startBreak(info)], state: .countdown(0))
    #expect(e == [HookEvent(trigger: .breakStart, kind: .short, seconds: 20, outcome: nil)])
}

@Test func plannedBreakStartAndEndMap() {
    var p = info; p.kind = .planned; p.total = 600
    #expect(hookEvents(for: [.startBreak(p)], state: .holdingOff).map(\.kind) == [.planned])
    let end = hookEvents(for: [.endBreak(.taken), .record(.breakEnded(.planned, .taken, 600))], state: .onBreak(p))
    #expect(end == [HookEvent(trigger: .breakEnd, kind: .planned, seconds: 600, outcome: "taken")])
}

@Test func skippedEndEmitsSkipAndEnd() {
    for o in [BreakOutcome.skipped, .emergency] {
        let e = hookEvents(for: [.endBreak(o), .record(.breakEnded(.short, o, 3))], state: .onBreak(info))
        #expect(e.map(\.trigger) == [.breakSkip, .breakEnd])
    }
}

@Test func snoozeMapsAndIgnoresOtherRecords() {
    #expect(hookEvents(for: [.record(.snoozed)], state: .warning(secondsLeft: 5)).map(\.trigger) == [.breakSnooze])
    let noise: [Effect] = [.record(.sessionEnded(duration: 1, target: 1)), .record(.deferred(1)), .record(.planned(UUID(), .skipped)),
                           .record(.naturalBreak(.short, 5)), .record(.naturalBreakUndone(removesSession: false, duration: nil))]
    #expect(hookEvents(for: noise, state: .working).isEmpty)
}

@Test func skipNextOutsideBreakFiresBreakSkip() {
    let e = hookEvents(for: [.record(.breakEnded(.long, .skipped, 0))], state: .working)
    #expect(e == [HookEvent(trigger: .breakSkip, kind: .long, seconds: 0, outcome: "skipped")])
}

@Test func environmentCarriesFields() {
    let env = hookEnvironment(HookEvent(trigger: .breakStart, kind: .short, seconds: 20, outcome: nil))
    #expect(env == ["GAZE_EVENT": "break_start", "GAZE_BREAK_KIND": "short", "GAZE_BREAK_SECONDS": "20"])
    let call = hookEnvironment(HookEvent(trigger: .breakEnd, kind: .custom, seconds: 5, outcome: "ended_by_call"))
    #expect(call["GAZE_OUTCOME"] == "ended_by_call" && call["GAZE_EVENT"] == "break_end")
    let o: [(BreakOutcome, String)] = [(.taken, "taken"), (.skipped, "skipped"), (.endedEarly, "ended_early"),
                                       (.endedByCall(taken: false), "ended_by_call"), (.endedByCall(taken: true), "ended_by_call"),
                                       (.emergency, "emergency"), (.snoozed, "snoozed")]
    for (b, s) in o { #expect(hookEvents(for: [.endBreak(b)], state: .onBreak(info)).last?.outcome == s) }
}

@Test func commandTextIsNeverInterpolated() {
    let cmd = "echo \"$GAZE_EVENT\" $(whoami)"
    let r = hookInvocation(.shell(cmd), inputFile: URL(filePath: "/tmp/x.json"))
    #expect(r.executable == "/bin/zsh" && r.arguments == ["-c", cmd])
}

@Test func shortcutGetsInputPath() {
    let r = hookInvocation(.shortcut("Log break"), inputFile: URL(filePath: "/tmp/x.json"))
    #expect(r.executable == "/usr/bin/shortcuts" && r.arguments == ["run", "Log break", "--input-path", "/tmp/x.json"])
}

@Test func appleScriptUsesOsascript() {
    let r = hookInvocation(.appleScript("beep"), inputFile: URL(filePath: "/tmp/x.json"))
    #expect(r.executable == "/usr/bin/osascript" && r.arguments == ["-e", "beep"])
}

@Test func truncateKeepsFirst4096Bytes() {
    let big = Data(repeating: UInt8(ascii: "a"), count: 1_000_000)
    #expect(HookLimits.truncate(big) == String(repeating: "a", count: 4096) + "…")
    #expect(HookLimits.truncate(Data("hi".utf8)) == "hi")
}

@Test func timeoutKillsTheWholeProcessGroup() throws {
    let start = Date()
    let r = try HookProcess.run(executable: "/bin/zsh", arguments: ["-c", "trap '' TERM; sleep 100 & wait"], environment: [:],
                                timeout: 1, killGrace: 2)
    #expect(Date().timeIntervalSince(start) < 4.5)
    #expect(r.killed)
    var gone = false
    for _ in 0..<20 where !gone { if killpg(r.pid, 0) == -1 && errno == ESRCH { gone = true } else { Thread.sleep(forTimeInterval: 0.1) } }
    #expect(gone)
}

@Test func runCapturesOutputAndEnvironment() throws {
    let r = try HookProcess.run(executable: "/bin/zsh", arguments: ["-c", "echo $FOO; echo err >&2"], environment: ["FOO": "bar"], timeout: 5, killGrace: 1)
    #expect(r.status == 0 && !r.killed && r.output.contains("bar") && r.output.contains("err"))
}

@Test func bigOutputIsDrainedAndTruncated() throws {
    let r = try HookProcess.run(executable: "/bin/zsh", arguments: ["-c", "head -c 2000000 /dev/zero | tr '\\0' a"], environment: [:], timeout: 10, killGrace: 1)
    #expect(r.status == 0 && r.output == String(repeating: "a", count: 4096) + "…")
}

@Test func childInheritsOnlyStdio() throws {
    func fds() throws -> Set<Int> {
        let r = try HookProcess.run(executable: "/bin/zsh", arguments: ["-c", "ls /dev/fd"], environment: [:], timeout: 5, killGrace: 1)
        return Set(r.output.split(separator: "\n").compactMap { Int($0) })
    }
    let baseline = try fds() // 0, 1, 2 plus whatever zsh and ls open themselves
    let extra = fcntl(open("/dev/null", O_RDONLY), F_DUPFD, 50) // inheritable: F_DUPFD clears FD_CLOEXEC
    defer { close(extra) }
    #expect(try fds() == baseline)
    #expect(!baseline.contains(Int(extra)) && baseline.isSuperset(of: [0, 1, 2]) && baseline.max()! < 10)
}

@Test func normalExitIsNotReportedKilled() throws {
    let r = try HookProcess.run(executable: "/bin/zsh", arguments: ["-c", "exit 3"], environment: [:], timeout: 5, killGrace: 1)
    #expect(r.status == 3 && !r.killed)
}

@Test func blankHookActionsAreDetected() {
    #expect(HookAction.shell("  \n\t").isBlank)
    #expect(HookAction.appleScript("").isBlank)
    #expect(HookAction.shortcut(" ").isBlank)
    #expect(!HookAction.shell("say hi").isBlank)
    #expect(!HookAction.shortcut("Focus").isBlank)
}
