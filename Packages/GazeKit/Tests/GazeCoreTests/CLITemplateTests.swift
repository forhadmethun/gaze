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
    #expect(try run(["status"], state: snapshot("warning", "1200", "1200")).out == "warning\n")
    #expect(try run(["status"], state: snapshot("paused", "10", "1200")).out == "paused\n")
    #expect(try run(["status"], state: snapshot("working", "1500", "1200")).out == "working\n")
}

@Test func statusWithoutStateFileExitsOne() throws {
    let r = try run(["status"])
    #expect(r.status == 1 && r.out.isEmpty)
}
