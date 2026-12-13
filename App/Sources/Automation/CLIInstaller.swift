import AppKit
import Foundation
import GazeCore
import GazeUI

/// Writes the bundled `gaze-cli.sh` with this build's URL scheme and support path filled in (Decision 10).
enum CLIInstaller {
    static let marker = "# installed by Gaze"
    /// Release `gaze`, Debug `gaze-dev`: the name is the URL scheme from Info.plist.
    static var scheme: String {
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]]
        return (types?.first?["CFBundleURLSchemes"] as? [String])?.first ?? "gaze"
    }

    @discardableResult
    static func install(to folder: URL) throws -> URL {
        guard let src = Bundle.main.url(forResource: "gaze-cli", withExtension: "sh"),
              let template = try? String(contentsOf: src, encoding: .utf8) else { throw CLIInstallError(errorDescription: "The script is missing from the app bundle.") }
        return try installCLI(template: template, scheme: scheme, supportPath: Paths.support.path(percentEncoded: false), to: folder)
    }

    /// The Settings button: pick a folder (default `~/.local/bin`), install, describe the result.
    @MainActor static func chooseAndInstall() async -> CLIInstallResult? {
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
            return CLIInstallResult(text: "Installed at \(dest.path(percentEncoded: false)). If `\(scheme)` isn't found in a new terminal, add: export PATH=\"\(pathExpr(folder)):$PATH\"", failed: false)
        } catch { return CLIInstallResult(text: "Install failed: \(error.localizedDescription)", failed: true) }
    }

    private static func pathExpr(_ folder: URL) -> String {
        let p = folder.standardizedFileURL.path(percentEncoded: false), home = URL.homeDirectory.path(percentEncoded: false)
        return p.hasPrefix(home + "/") ? "$HOME" + p.dropFirst(home.count) : p
    }
}
