import AppKit
import Foundation
import GazeCore

/// Writes the bundled `gaze-cli.sh` with this build's URL scheme and support path filled in (Decision 10).
enum CLIInstaller {
    static let marker = "# installed by Gaze"
    /// Release `gaze`, Debug `gaze-dev`: the name is the URL scheme from Info.plist.
    static var scheme: String {
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]]
        return (types?.first?["CFBundleURLSchemes"] as? [String])?.first ?? "gaze"
    }

    struct Failure: LocalizedError {
        let errorDescription: String?
    }

    @discardableResult
    static func install(to folder: URL) throws -> URL {
        guard let src = Bundle.main.url(forResource: "gaze-cli", withExtension: "sh"),
              let template = try? String(contentsOf: src, encoding: .utf8) else { throw Failure(errorDescription: "The script is missing from the app bundle.") }
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let dest = folder.appending(path: scheme)
        // Never overwrite a file Gaze didn't write.
        if let old = try? String(contentsOf: dest, encoding: .utf8), old.split(separator: "\n", maxSplits: 2).dropFirst().first != Substring(marker) {
            throw Failure(errorDescription: "\(dest.path(percentEncoded: false)) exists and was not installed by Gaze.")
        }
        let script = renderCLI(template: template, scheme: scheme, supportPath: Paths.support.path(percentEncoded: false))
        try script.write(to: dest, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dest.path(percentEncoded: false))
        return dest
    }

    /// Whether `folder` is on the PATH of the user's login shell. The app's own PATH is launchd's minimal one, so it
    /// can't answer this; nil when the shell didn't answer within 3 s.
    static func isOnShellPath(_ folder: URL) async -> Bool? {
        await Task.detached {
            let p = Process()
            p.executableURL = URL(filePath: "/bin/zsh")
            p.arguments = ["-lc", "echo $PATH"]
            let out = Pipe()
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            p.standardInput = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return nil }
            let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + 3, execute: killer)
            let data = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            killer.cancel()
            guard p.terminationStatus == 0 else { return nil }
            let dir = folder.standardizedFileURL.path(percentEncoded: false)
            return String(decoding: data, as: UTF8.self).split(whereSeparator: { $0 == ":" || $0.isNewline }).contains { String($0) == dir }
        }.value
    }

    /// The Settings button: pick a folder (default `~/.local/bin`), install, describe the result.
    @MainActor static func chooseAndInstall() async -> String? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = URL.homeDirectory.appending(path: ".local/bin", directoryHint: .isDirectory)
        panel.message = "Choose a folder for the \(scheme) command"
        panel.prompt = "Install"
        guard panel.runModal() == .OK, let folder = panel.url else { return nil }
        do {
            let dest = try install(to: folder)
            let hint = "Installed \(dest.path(percentEncoded: false))."
            switch await isOnShellPath(folder) {
            case true?: return hint + " It is on your shell PATH: run `\(scheme) status` in a new terminal."
            case false?: return hint + " The folder is not on your shell PATH. Add this to ~/.zshrc: export PATH=\"\(Self.pathExpr(folder)):$PATH\""
            case nil: return hint + " Could not check your shell PATH. If `\(scheme)` is not found, add this to ~/.zshrc: export PATH=\"\(Self.pathExpr(folder)):$PATH\""
            }
        } catch { return "Install failed: \(error.localizedDescription)" }
    }

    private static func pathExpr(_ folder: URL) -> String {
        let p = folder.standardizedFileURL.path(percentEncoded: false), home = URL.homeDirectory.path(percentEncoded: false)
        return p.hasPrefix(home + "/") ? "$HOME" + p.dropFirst(home.count) : p
    }
}
