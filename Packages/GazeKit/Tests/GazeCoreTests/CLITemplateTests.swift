import Foundation
import Testing
@testable import GazeCore

private let template: String = {
    let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    return try! String(contentsOf: root.appending(path: "App/Resources/gaze-cli.sh"), encoding: .utf8)
}()

private func zsh(_ args: [String]) throws -> (status: Int32, out: String, err: String) {
    let p = Process() // args[0] is a script path for zsh
    p.executableURL = URL(filePath: "/bin/zsh")
    p.arguments = args
    let o = Pipe(), e = Pipe()
    p.standardOutput = o; p.standardError = e
    try p.run()
    p.waitUntilExit()
    return (p.terminationStatus, String(decoding: o.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self),
            String(decoding: e.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
}

/// Writes the rendered script and a support dir holding `state` (if any), runs the script.
private func run(_ args: [String], state: String? = nil) throws -> (status: Int32, out: String, err: String) {
    let dir = FileManager.default.temporaryDirectory.appending(path: "gaze-cli-\(UUID().uuidString)/Application Support/x", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir.deletingLastPathComponent().deletingLastPathComponent()) }
    if let state { try state.write(to: dir.appending(path: "state.json"), atomically: true, encoding: .utf8) }
    let script = dir.deletingLastPathComponent().appending(path: "gaze")
    try renderCLI(template: template, scheme: "gaze-test", supportPath: dir.path(percentEncoded: false)).write(to: script, atomically: true, encoding: .utf8)
    return try zsh([script.path(percentEncoded: false)] + args) // zsh runs the file, so no chmod needed
}

private func snapshot(_ tag: String, _ active: String, _ due: String) -> String {
    #"{"snapshot":{"stateTag":"\#(tag)","activeWork":\#(active),"dueAtWork":\#(due)},"cleanExit":true}"#
}

@Test func renderReplacesBothPlaceholders() {
    let out = renderCLI(template: template, scheme: "gaze-dev", supportPath: "/Users/a/Library/Application Support/dev.gaze.Gaze.debug")
    #expect(out.contains("gaze-dev://"))
    #expect(out.contains("\"/Users/a/Library/Application Support/dev.gaze.Gaze.debug/state.json\""))
    #expect(!out.contains("__SCHEME__") && !out.contains("__SUPPORT__"))
    #expect(template.hasPrefix("#!/bin/zsh\n# installed by Gaze\n"))
}

@Test func supportPathIsEscapedForDoubleQuotes() {
    #expect(renderCLI(template: "\"__SUPPORT__\"", scheme: "s", supportPath: #"a"$b`c\"#) == #""a\"\$b\`c\\""#)
}

@Test func renderedScriptPassesSyntaxCheck() throws {
    let f = FileManager.default.temporaryDirectory.appending(path: "gaze-syntax-\(UUID().uuidString).sh")
    defer { try? FileManager.default.removeItem(at: f) }
    try renderCLI(template: template, scheme: "gaze-dev", supportPath: "/tmp/x y").write(to: f, atomically: true, encoding: .utf8)
    let r = try zsh(["-n", f.path(percentEncoded: false)])
    #expect(r.status == 0, "\(r.err)")
}

@Test func noArgsAndHelpPrintUsageAndExitZero() throws {
    for args in [[], ["help"]] {
        let r = try run(args)
        #expect(r.status == 0 && r.out.hasPrefix("usage: gaze"))
    }
}

@Test func badInputExitsTwoWithUsageOnStderr() throws {
    for args in [["pause", "abc"], ["break", "1;rm"], ["break", "-5"], ["break", "1.5"], ["pause", ""], ["frobnicate"], ["presenting"], ["presenting", "maybe"], ["resume", "x"], ["pause", "1", "2"]] {
        let r = try run(args)
        #expect(r.status == 2 && r.err.hasPrefix("usage: gaze") && r.out.isEmpty, "\(args)")
    }
}

@Test func statusRoundsUpAndHandlesFloats() throws {
    #expect(try run(["status"], state: snapshot("working", "100.5", "1300")).out == "working · next break in 20 min\n")
    #expect(try run(["status"], state: snapshot("deferred", "0", "60.2")).out == "deferred · next break in 2 min\n")
    #expect(try run(["status"], state: snapshot("working", "5", "1200")).out == "working · next break in 20 min\n")
    #expect(try run(["status"], state: snapshot("working", "0", "1210")).out == "working · next break in 21 min\n")
    #expect(try run(["status"], state: snapshot("warning", "1200", "1200")).out == "warning\n")
    #expect(try run(["status"], state: snapshot("paused", "10", "1200")).out == "paused\n")
    #expect(try run(["status"], state: snapshot("working", "1500", "1200")).out == "working\n")
}

@Test func statusWithoutStateFileExitsOne() throws {
    let r = try run(["status"])
    #expect(r.status == 1 && r.out.isEmpty)
}

@Test func statusWithMissingKeyExitsOneCleanly() throws {
    let r = try run(["status"], state: #"{"snapshot":{"stateTag":"working"}}"#)
    #expect(r.status == 1 && r.err == "gaze: unreadable state file\n" && r.out.isEmpty)
}

// MARK: installCLI

private let tpl = "#!/bin/zsh\n# installed by Gaze\necho __SCHEME__ \"__SUPPORT__\"\n"

private func tmp() throws -> URL {
    let d = FileManager.default.temporaryDirectory.appending(path: "gaze-inst-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
    return d
}

private func install(_ d: URL) throws -> URL { try installCLI(template: tpl, scheme: "gaze-test", supportPath: "/s p", to: d) }

@Test func installCreatesMissingFolderWithMode755() throws {
    let root = try tmp(); defer { try? FileManager.default.removeItem(at: root) }
    let dest = try install(root.appending(path: "a/b"))
    #expect(dest.lastPathComponent == "gaze-test")
    #expect(try String(contentsOf: dest, encoding: .utf8) == "#!/bin/zsh\n# installed by Gaze\necho gaze-test \"/s p\"\n")
    #expect((try FileManager.default.attributesOfItem(atPath: dest.path(percentEncoded: false))[.posixPermissions] as? Int) == 0o755)
    #expect(try FileManager.default.contentsOfDirectory(atPath: dest.deletingLastPathComponent().path(percentEncoded: false)) == ["gaze-test"])
}

@Test func installOverwritesItsOwnFile() throws {
    let root = try tmp(); defer { try? FileManager.default.removeItem(at: root) }
    try "#!/bin/zsh\n# installed by Gaze\nold\n".write(to: root.appending(path: "gaze-test"), atomically: true, encoding: .utf8)
    let dest = try install(root)
    #expect(try String(contentsOf: dest, encoding: .utf8).contains("echo gaze-test"))
}

@Test func installRefusesForeignFiles() throws {
    let fm = FileManager.default
    func refused(_ make: (URL) throws -> Void) throws {
        let root = try tmp(); defer { try? fm.removeItem(at: root) }
        try make(root.appending(path: "gaze-test"))
        #expect(throws: CLIInstallError.self) { try install(root) }
    }
    try refused { try "#!/bin/sh\necho mine\n".write(to: $0, atomically: true, encoding: .utf8) }
    try refused { try "echo no shebang\n# installed by Gaze\n".write(to: $0, atomically: true, encoding: .utf8) }
    try refused { try Data([0xFF, 0xFE, 0x00, 0x80]).write(to: $0) }
    try refused { try fm.createDirectory(at: $0, withIntermediateDirectories: true) }
    try refused { // a symlink is foreign even when it points at our own file
        let real = $0.deletingLastPathComponent().appending(path: "real")
        try "#!/bin/zsh\n# installed by Gaze\n".write(to: real, atomically: true, encoding: .utf8)
        try fm.createSymbolicLink(at: $0, withDestinationURL: real)
    }
}
