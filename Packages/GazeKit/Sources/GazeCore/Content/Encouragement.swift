import Foundation

/// The encouraging line on a break: a proverb or quote with its credit, or an uncredited tip.
public struct Encouragement: Codable, Equatable, Hashable, Sendable {
    public var text: String
    public var by: String?
    /// Fetched from ZenQuotes, whose terms require naming them.
    public var online: Bool

    public init(text: String, by: String? = nil, online: Bool = false) { self.text = text; self.by = by; self.online = online }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decode(String.self, forKey: .text)
        by = try c.decodeIfPresent(String.self, forKey: .by)
        online = try c.decodeIfPresent(Bool.self, forKey: .online) ?? false
    }

    public var credit: String? { by.map { online ? "\($0) · ZenQuotes" : $0 } }
    /// Only credited lines are quotations.
    public var display: String { by == nil ? text : "“\(text)”" }
}
