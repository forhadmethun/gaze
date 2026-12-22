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
}
