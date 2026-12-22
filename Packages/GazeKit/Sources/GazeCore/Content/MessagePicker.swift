import Foundation

/// Chooses each break's headline and idea. Random or sequential, both never repeat an item until its pool is exhausted.
public struct MessagePicker: Codable, Equatable, Sendable {
    /// Items shown in the current pass, keyed by text, so editing a pool never shifts or breaks what counts as used.
    var usedHeadlines: Set<String> = []
    var usedIdeas: Set<String> = []
    /// The last pick per pool, kept out of the first pick of a new pass so nothing shows twice in a row.
    var lastHeadline: String?
    var lastIdea: String?
    /// Optional so a picker file from before these existed still loads.
    var usedEncouragements: Set<String>?
    var lastEncouragement: String?

    public static let fallbackHeadline = "Look away from the screen."

    public init() {}

    /// Headline: my messages plus enabled quotes. Idea: enabled ideas; a long break prefers `long` ideas when any are enabled.
    public mutating func next(kind: BreakKind, content: ContentSettings, rng: inout some RandomNumberGenerator) -> (headline: String, idea: Idea?) {
        let messages = content.myMessages.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let headlines = messages + (content.useQuotes ? Self.enabled(BundledContent.quotes, content.disabledQuotes) : [])
        let ideas = content.useIdeas ? Self.enabled(BundledContent.ideas, content.disabledIdeas) : []
        let longIdeas = ideas.filter(\.long)
        let ideaPool = kind == .long && !longIdeas.isEmpty ? longIdeas : ideas
        // Forget items that left the pools, so the used sets stay bounded.
        usedHeadlines.formIntersection(headlines)
        usedIdeas.formIntersection(ideas.map(\.text))
        let mode = content.mode(for: kind)
        let headline = Self.pick(headlines, used: &usedHeadlines, last: &lastHeadline, mode: mode, rng: &rng) ?? Self.fallbackHeadline
        let ideaText = Self.pick(ideaPool.map(\.text), used: &usedIdeas, last: &lastIdea, mode: mode, rng: &rng)
        return (headline, ideaText.flatMap { t in ideaPool.first { $0.text == t } })
    }

    /// The encouraging line: bundled lines, plus the fetched ones while the user wants them. Always random.
    public mutating func nextEncouragement(content: ContentSettings, online: [Encouragement],
                                           rng: inout some RandomNumberGenerator) -> Encouragement? {
        guard content.showEncouragement else { return nil }
        let pool = BundledContent.encouragements + (content.wantsOnlineQuotes ? online : [])
        let texts = pool.map(\.text)
        var used = (usedEncouragements ?? []).intersection(texts)
        let text = Self.pick(texts, used: &used, last: &lastEncouragement, mode: .random, rng: &rng)
        usedEncouragements = used
        return pool.first { $0.text == text }
    }

    private static func enabled<T>(_ items: [T], _ disabled: Set<Int>) -> [T] {
        items.enumerated().filter { !disabled.contains($0.offset) }.map(\.element)
    }

    private static func pick(_ pool: [String], used: inout Set<String>, last: inout String?, mode: PickMode,
                             rng: inout some RandomNumberGenerator) -> String? {
        guard !pool.isEmpty else { return nil }
        var fresh = pool.filter { !used.contains($0) }
        if fresh.isEmpty { // pass complete: start a new one, without repeating the previous pick back to back
            used.subtract(pool)
            fresh = pool.filter { $0 != last }
            if fresh.isEmpty { fresh = pool }
        }
        let item = mode == .sequential ? fresh[0] : fresh.randomElement(using: &rng)!
        used.insert(item)
        last = item
        return item
    }
}

/// `<support>/picker.json`. A missing or corrupt file gives a fresh picker; losing the pass history is harmless.
public final class PickerStore: Sendable {
    private let fileURL: URL

    public init(directory: URL) { fileURL = directory.appending(path: "picker.json") }

    public func load() -> MessagePicker {
        guard let data = try? Data(contentsOf: fileURL) else { return MessagePicker() }
        return (try? JSONDecoder().decode(MessagePicker.self, from: data)) ?? MessagePicker()
    }

    public func save(_ p: MessagePicker) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(p).write(to: fileURL, options: .atomic)
    }
}
