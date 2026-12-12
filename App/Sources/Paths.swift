import Foundation

enum Paths {
    /// `~/Library/Application Support/<bundle id>/`, created on first use (the stores don't create it).
    static let support: URL = {
        let url = URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier ?? "dev.gaze.Gaze", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
}
