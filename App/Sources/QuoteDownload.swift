import Foundation

/// The only network code in Gaze. `QuoteFetcher` calls it, and only while the user has online quotes switched on.
enum QuoteDownload {
    private static let url = URL(string: "https://zenquotes.io/api/quotes")!
    private static let maxBytes = 262_144

    static func load() async throws -> Data {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 15
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.httpCookieStorage = nil
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            guard data.count <= maxBytes else { throw URLError(.dataLengthExceedsMaximum) }
        }
        return data
    }
}
