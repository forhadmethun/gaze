import AppKit
import Foundation
import Testing
@testable import GazeCore

@Suite struct MessagePickerTests {
    private func messages(_ m: [String], mode: PickMode = .random) -> ContentSettings {
        ContentSettings(myMessages: m, useQuotes: false, useIdeas: false, mode: mode)
    }

    @Test func sequentialNoRepeatUntilExhausted() {
        var p = MessagePicker(); var rng = SeededRNG(1)
        let c = ContentSettings(myMessages: ["a", "b", "c"], useQuotes: false, useIdeas: false, mode: .sequential)
        let got = (0..<3).map { _ in p.next(kind: .short, content: c, rng: &rng).headline }
        #expect(Set(got) == ["a", "b", "c"])
        #expect(got == ["a", "b", "c"]) // in order
        #expect(p.next(kind: .short, content: c, rng: &rng).headline == "a") // wraps after exhaustion
    }

    @Test func randomNoRepeatUntilExhausted() {
        for seed in UInt64(1)...20 {
            var p = MessagePicker(); var rng = SeededRNG(seed)
            let c = messages(["a", "b", "c", "d", "e"])
            let got = (0..<5).map { _ in p.next(kind: .short, content: c, rng: &rng).headline }
            #expect(Set(got).count == 5)
            let more = (0..<5).map { _ in p.next(kind: .short, content: c, rng: &rng).headline }
            #expect(Set(more).count == 5) // second round is also a full pass
        }
    }

    @Test func emptyPoolsFallBack() {
        var p = MessagePicker(); var rng = SeededRNG(1)
        let r = p.next(kind: .short, content: messages([]), rng: &rng)
        #expect(r.headline == "Look away from the screen." && r.idea == nil)
        // Blank messages and everything disabled count as empty too.
        var c = ContentSettings(myMessages: ["  "])
        c.disabledQuotes = Set(BundledContent.quotes.indices); c.disabledIdeas = Set(BundledContent.ideas.indices)
        let r2 = p.next(kind: .long, content: c, rng: &rng)
        #expect(r2.headline == "Look away from the screen." && r2.idea == nil)
    }

    @Test func bundledContentSizes() {
        #expect(BundledContent.quotes.count == 80 && BundledContent.ideas.count == 30 && BundledContent.quotes.allSatisfy { $0.count <= 90 })
        #expect(Set(BundledContent.quotes).count == 80 && Set(BundledContent.ideas.map(\.text)).count == 30)
        #expect(BundledContent.ideas.filter(\.long).count >= 8)
    }

    @Test func everyIdeaSymbolExists() {
        for idea in BundledContent.ideas {
            #expect(NSImage(systemSymbolName: idea.symbol, accessibilityDescription: nil) != nil, "\(idea.symbol) is not an SF Symbol")
        }
    }

    @Test func headlinesMixMessagesAndEnabledQuotes() {
        var p = MessagePicker(); var rng = SeededRNG(3)
        var c = ContentSettings(myMessages: ["mine"], useQuotes: true, useIdeas: false, mode: .sequential)
        c.disabledQuotes = Set(BundledContent.quotes.indices.dropFirst(2)) // only quotes 0 and 1 enabled
        let got = (0..<3).map { _ in p.next(kind: .short, content: c, rng: &rng).headline }
        #expect(got == ["mine", BundledContent.quotes[0], BundledContent.quotes[1]])
    }

    @Test func longBreaksPreferLongIdeas() {
        var p = MessagePicker(); var rng = SeededRNG(4)
        let c = ContentSettings(useQuotes: false, useIdeas: true)
        for _ in 0..<20 { #expect(p.next(kind: .long, content: c, rng: &rng).idea?.long == true) }
        // With every long idea disabled, long breaks fall back to the rest.
        var d = c
        d.disabledIdeas = Set(BundledContent.ideas.indices.filter { BundledContent.ideas[$0].long })
        #expect(p.next(kind: .long, content: d, rng: &rng).idea?.long == false)
        // Short breaks draw from all enabled ideas, so a full pass covers every idea once.
        var q = MessagePicker()
        let all = (0..<30).compactMap { _ in q.next(kind: .short, content: c, rng: &rng).idea?.text }
        #expect(Set(all).count == 30)
    }

    @Test func poolChangesNeverCrashOrRepeatEarly() {
        var p = MessagePicker(); var rng = SeededRNG(5)
        let pick = { (m: [String]) in p.next(kind: .short, content: messages(m, mode: .sequential), rng: &rng).headline }
        #expect((0..<4).map { _ in pick(["a", "b", "c", "d", "e"]) } == ["a", "b", "c", "d"])
        // The pool shrinks to fewer items than were used and gains a new one: the new one comes first, then a new pass.
        #expect(pick(["a", "x"]) == "x")
        #expect(pick(["a", "x"]) == "a")
        // The pool grows again: only "a" was used in this pass, so the rest come before it repeats.
        #expect((0..<4).map { _ in pick(["a", "b", "c", "x", "y"]) } == ["b", "c", "x", "y"])
        #expect(pick(["a", "b", "c", "x", "y"]) == "a")
        // Disabled indices past the end of the bundle are ignored.
        var c = ContentSettings(); c.disabledQuotes = [999, -1]; c.disabledIdeas = [12_345]
        #expect(!p.next(kind: .short, content: c, rng: &rng).headline.isEmpty)
    }

    @Test func pickerStoreRoundTripsAndSurvivesCorruptFile() throws {
        let dir = tempDir(), store = PickerStore(directory: dir)
        #expect(store.load() == MessagePicker()) // missing file
        var p = MessagePicker(); var rng = SeededRNG(6)
        _ = p.next(kind: .short, content: messages(["a", "b"]), rng: &rng)
        try store.save(p)
        #expect(store.load() == p)
        try Data("not json".utf8).write(to: dir.appending(path: "picker.json"))
        #expect(store.load() == MessagePicker())
    }

    @Test func contentSettingsDecodeTolerantly() throws {
        let c = try JSONDecoder().decode(ContentSettings.self, from: Data(#"{"mode":"sequential","useQuotes":false}"#.utf8))
        #expect(c.mode == .sequential && !c.useQuotes && c.useIdeas && c.toastLines == ContentSettings().toastLines)
        let i = try JSONDecoder().decode(Idea.self, from: Data(#"{"text":"t","symbol":"eye"}"#.utf8))
        #expect(i == Idea(text: "t", symbol: "eye", long: false))
    }
}

@Suite struct MessagePickerFollowUpTests {
    @Test func eachBreakKindUsesItsOwnMode() {
        var p = MessagePicker(); var rng = SeededRNG(7)
        var c = ContentSettings(myMessages: ["a", "b", "c", "d", "e", "f"], useQuotes: false, useIdeas: false, mode: .random)
        c.longMode = .sequential
        #expect(p.next(kind: .long, content: c, rng: &rng).headline == "a")
        #expect(p.next(kind: .long, content: c, rng: &rng).headline == "b")
        c.mode = .sequential; c.longMode = .random
        #expect(p.next(kind: .short, content: c, rng: &rng).headline == "c")
    }

    @Test func randomNeverRepeatsAcrossPassBoundary() {
        for seed in UInt64(1)...200 {
            var p = MessagePicker(); var rng = SeededRNG(seed)
            let c = ContentSettings(myMessages: ["a", "b", "c"], useQuotes: false, useIdeas: true)
            var last: (String, String?) = ("", nil)
            for _ in 0..<12 {
                let r = p.next(kind: .short, content: c, rng: &rng)
                #expect(r.headline != last.0 && r.idea?.text != last.1)
                last = (r.headline, r.idea?.text)
            }
        }
        // A one-item pool still repeats (nothing else to show).
        var p = MessagePicker(); var rng = SeededRNG(1)
        let one = ContentSettings(myMessages: ["only"], useQuotes: false, useIdeas: false)
        #expect(p.next(kind: .short, content: one, rng: &rng).headline == "only")
        #expect(p.next(kind: .short, content: one, rng: &rng).headline == "only")
    }

    @Test func validatedDedupesMessagesAndToastLines() {
        var s = GazeSettings()
        s.content.myMessages = ["a", "", "b", "a", "  ", "b", "c"]
        s.content.toastLines = ["x", "x", "", "y"]
        #expect(s.validated().content.myMessages == ["a", "", "b", "  ", "c"])
        #expect(s.validated().content.toastLines == ["x", "", "y"])
    }

    @Test func blankRowSurvivesValidated() {
        var s = GazeSettings()
        s.content.myMessages = ["a", ""]
        #expect(s.validated().content.myMessages == ["a", ""])
    }
}
