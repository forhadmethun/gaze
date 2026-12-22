import Foundation

/// A break idea with its SF Symbol. `long` ideas need a few minutes and are preferred for long breaks.
public struct Idea: Codable, Equatable, Hashable, Sendable {
    public var text: String
    public var symbol: String
    public var long: Bool

    public init(text: String, symbol: String, long: Bool = false) { self.text = text; self.symbol = symbol; self.long = long }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decode(String.self, forKey: .text)
        symbol = try c.decode(String.self, forKey: .symbol)
        long = try c.decodeIfPresent(Bool.self, forKey: .long) ?? false
    }
}

/// Quotes and ideas written for Gaze. Settings disable them by index, so new entries are only ever appended.
public enum BundledContent {
    public static let quotes: [String] = load("quotes")
    public static let ideas: [Idea] = load("ideas")
    public static let encouragements: [Encouragement] = load("encouragements")

    private static func load<T: Decodable>(_ name: String) -> [T] {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([T].self, from: data)) ?? []
    }
}
