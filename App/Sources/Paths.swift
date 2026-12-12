import Foundation
import os

enum Paths {
    /// `~/Library/Application Support/<bundle id>/`, created on first use (the stores don't create it).
    static let support: URL = {
        let url = URL.applicationSupportDirectory.appending(path: Bundle.main.bundleIdentifier ?? "dev.gaze.Gaze", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
}

extension Logger {
    /// Subsystem is the bundle id, so Debug ("dev.gaze.Gaze.debug") and Release logs stay apart.
    init(category: String) { self.init(subsystem: Bundle.main.bundleIdentifier ?? "dev.gaze.Gaze", category: category) }
}
