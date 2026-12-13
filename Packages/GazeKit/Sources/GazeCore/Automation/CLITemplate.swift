import Foundation

/// Fills the CLI template's `__SCHEME__` and `__SUPPORT__`. The support path sits inside double quotes in the script,
/// so `\ " $ \`` are escaped.
public func renderCLI(template: String, scheme: String, supportPath: String) -> String {
    var path = ""
    for c in supportPath {
        if "\\\"$`".contains(c) { path.append("\\") }
        path.append(c)
    }
    return template.replacingOccurrences(of: "__SCHEME__", with: scheme).replacingOccurrences(of: "__SUPPORT__", with: path)
}

public struct CLIInstallError: Error, LocalizedError, Equatable {
    public let errorDescription: String?
    public init(errorDescription: String?) { self.errorDescription = errorDescription }
}

/// Writes the rendered script to `folder/<scheme>`, creating the folder. It replaces only a regular file whose
/// first two lines are the shebang and `# installed by Gaze`; anything else at that path (a symlink, a directory,
/// a foreign or binary file) is refused. The file is chmodded before it is renamed into place.
@discardableResult
public func installCLI(template: String, scheme: String, supportPath: String, to folder: URL) throws -> URL {
    let fm = FileManager.default
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    let dest = folder.appending(path: scheme)
    let destPath = dest.path(percentEncoded: false)
    // attributesOfItem does not follow symlinks, so a symlink reports .typeSymbolicLink.
    if let attrs = try? fm.attributesOfItem(atPath: destPath) {
        let refusal = CLIInstallError(errorDescription: "\(destPath) already exists and was not installed by Gaze, so it was left alone.")
        guard attrs[.type] as? FileAttributeType == .typeRegular, let data = fm.contents(atPath: destPath),
              let text = String(data: data, encoding: .utf8) else { throw refusal }
        let lines = text.split(separator: "\n", maxSplits: 2, omittingEmptySubsequences: false)
        guard lines.count >= 2, lines[0] == "#!/bin/zsh", lines[1] == "# installed by Gaze" else { throw refusal }
    }
    let temp = folder.appending(path: ".\(scheme)-\(UUID().uuidString).tmp")
    let tempPath = temp.path(percentEncoded: false)
    do {
        try renderCLI(template: template, scheme: scheme, supportPath: supportPath).write(to: temp, atomically: false, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tempPath)
        guard rename(tempPath, destPath) == 0 else { throw CLIInstallError(errorDescription: "Could not write \(destPath): \(String(cString: strerror(errno)))") }
    } catch {
        try? fm.removeItem(at: temp)
        throw error
    }
    return dest
}
