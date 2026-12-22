import Foundation

/// Quotes fetched from ZenQuotes and when they were fetched.
public struct OnlineQuotes: Codable, Equatable, Sendable {
    public static let maxCount = 500
    /// Newest first.
    public private(set) var quotes: [Encouragement] = []
    public private(set) var lastSuccess: Date?
    public private(set) var lastAttempt: Date?

    public init() {}

    /// Daily, and no sooner than an hour after a failure. A date in the future means the clock moved: fetch.
    public func isDue(now: Date) -> Bool {
        func passed(_ interval: TimeInterval, since date: Date?) -> Bool {
            date.map { now < $0 || now.timeIntervalSince($0) >= interval } ?? true
        }
        return passed(86_400, since: lastSuccess) && passed(3_600, since: lastAttempt)
    }

    /// The usable entries of an API answer, or nil if there are none (an error notice, a Wi-Fi login page).
    public static func parse(_ data: Data) -> [Encouragement]? {
        struct Entry: Decodable { var q: String?; var a: String? }
        guard let entries = try? JSONDecoder().decode([Entry].self, from: data) else { return nil }
        let usable = entries.compactMap { e -> Encouragement? in
            let text = clean(e.q), by = clean(e.a)
            guard !text.isEmpty, text.count <= 90, !by.isEmpty, by.lowercased() != "zenquotes.io" else { return nil }
            return Encouragement(text: text, by: by, online: true)
        }
        return usable.isEmpty ? nil : usable
    }

    public mutating func add(_ new: [Encouragement], now: Date) {
        var known = Set((quotes + BundledContent.encouragements).map(Self.key))
        let fresh = new.filter { known.insert(Self.key($0)).inserted }
        quotes = Array((fresh + quotes).prefix(Self.maxCount))
        lastSuccess = now; lastAttempt = now
    }

    public mutating func failed(now: Date) { lastAttempt = now }

    private static func clean(_ s: String?) -> String { (s ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ") }
    /// Ignores case and punctuation, so the same quote typed differently counts as known.
    private static func key(_ e: Encouragement) -> String { e.text.lowercased().filter { $0.isLetter || $0.isNumber } }
}

/// `<support>/online-quotes.json`. A missing or corrupt file counts as empty: it is only a cache.
public final class OnlineQuotesStore: Sendable {
    private let fileURL: URL

    public init(directory: URL) { fileURL = directory.appending(path: "online-quotes.json") }

    public func load() -> OnlineQuotes {
        guard let data = try? Data(contentsOf: fileURL) else { return OnlineQuotes() }
        return (try? JSONDecoder().decode(OnlineQuotes.self, from: data)) ?? OnlineQuotes()
    }

    public func save(_ q: OnlineQuotes) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(q).write(to: fileURL, options: .atomic)
    }

    public func delete() throws {
        do { try FileManager.default.removeItem(at: fileURL) } catch CocoaError.fileNoSuchFile {}
    }
}
