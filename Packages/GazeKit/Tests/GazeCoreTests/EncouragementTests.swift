import Foundation
import Testing
@testable import GazeCore

@Suite struct EncouragementTests {
    @Test func bundledLinesAreUsable() {
        let all = BundledContent.encouragements
        #expect(all.count >= 250)
        #expect(all.allSatisfy { !$0.text.isEmpty && $0.text.count <= 90 && !$0.online })
        #expect(all.allSatisfy { $0.by.map { !$0.isEmpty && $0.count <= 40 } ?? true })
        #expect(Set(all.map { $0.text.lowercased() }).count == all.count)
    }

    @Test func creditAndQuotationMarks() {
        #expect(Encouragement(text: "Go", by: "Seneca").credit == "Seneca")
        #expect(Encouragement(text: "Go", by: "A", online: true).credit == "A · ZenQuotes")
        #expect(Encouragement(text: "Go", by: "Seneca").display == "“Go”")
        #expect(Encouragement(text: "Do one thing.").display == "Do one thing.") // a tip is not a quotation
        #expect(Encouragement(text: "Do one thing.").credit == nil)
    }

    @Test func encouragementNeverRepeatsWithinAPass() {
        var p = MessagePicker(); var rng = SeededRNG(1); let c = ContentSettings()
        let n = BundledContent.encouragements.count
        let got = (0..<n).compactMap { _ in p.nextEncouragement(content: c, online: [], rng: &rng)?.text }
        #expect(Set(got).count == n)
    }

    @Test func onlineLinesJoinOnlyWhenWanted() {
        let extra = [Encouragement(text: "Invented line", by: "Nobody", online: true)]
        func seen(_ c: ContentSettings) -> Bool {
            var p = MessagePicker(); var rng = SeededRNG(2)
            return (0...BundledContent.encouragements.count).contains { _ in
                p.nextEncouragement(content: c, online: extra, rng: &rng)?.online == true
            }
        }
        var c = ContentSettings()
        #expect(!seen(c))
        c.fetchQuotesOnline = true
        #expect(seen(c))
    }

    @Test func switchedOffGivesNoLine() {
        var p = MessagePicker(); var rng = SeededRNG(3); var c = ContentSettings()
        c.showEncouragement = false; c.fetchQuotesOnline = true
        #expect(p.nextEncouragement(content: c, online: [], rng: &rng) == nil)
        #expect(!c.wantsOnlineQuotes)
    }

    @Test func olderPickerFileKeepsItsHistory() throws {
        let old = #"{"usedHeadlines":["a"],"usedIdeas":["b"],"lastHeadline":"a","lastIdea":"b"}"#
        let p = try JSONDecoder().decode(MessagePicker.self, from: Data(old.utf8))
        #expect(p.usedHeadlines == ["a"] && p.usedIdeas == ["b"])
    }

    @Test func olderContentSettingsGetTheDefaults() throws {
        let c = try JSONDecoder().decode(ContentSettings.self, from: Data(#"{"useQuotes":false}"#.utf8))
        #expect(c.showEncouragement && !c.fetchQuotesOnline && !c.useQuotes)
    }
}
