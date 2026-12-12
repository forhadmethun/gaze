import Foundation

public final class SettingsStore: Sendable {
    private let fileURL: URL

    public init(directory: URL) { fileURL = directory.appending(path: "settings.json") }

    /// Defaults on a missing file. A corrupt file is kept as `settings.json.bad-<unix>` and defaults returned.
    public func load() -> GazeSettings {
        guard let data = try? Data(contentsOf: fileURL) else { return GazeSettings() }
        do {
            return try JSONDecoder().decode(GazeSettings.self, from: data).validated()
        } catch {
            let bad = fileURL.deletingLastPathComponent()
                .appending(path: "settings.json.bad-\(Int(Date().timeIntervalSince1970))")
            try? FileManager.default.removeItem(at: bad)
            try? FileManager.default.moveItem(at: fileURL, to: bad)
            return GazeSettings()
        }
    }

    public func save(_ s: GazeSettings) throws { try Self.encode(s).write(to: fileURL, options: .atomic) }

    public func export(to url: URL) throws { try Self.encode(load()).write(to: url, options: .atomic) }

    public func importSettings(from url: URL) throws -> GazeSettings {
        try JSONDecoder().decode(GazeSettings.self, from: Data(contentsOf: url)).validated()
    }

    private static func encode(_ s: GazeSettings) throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try e.encode(s)
    }
}
