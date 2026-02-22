import Foundation
import SwiftData

@Model
final class ChatTurn {
    var id: UUID = UUID()
    var paperID: UUID = UUID()          // plain UUID — filtered via #Predicate
    var role: String = "user"           // "user" | "assistant"
    var content: String = ""
    var createdAt: Date = Date()
    var citedPages: [Int] = []          // 0-based page indices extracted from [Page N] refs
    var highlightID: UUID? = nil        // set when the turn was triggered by "Ask AI" on a highlight

    init(paperID: UUID, role: String, content: String, highlightID: UUID? = nil) {
        self.id = UUID()
        self.paperID = paperID
        self.role = role
        self.content = content
        self.createdAt = Date()
        self.citedPages = ChatTurn.extractCitedPages(from: content)
        self.highlightID = highlightID
    }

    /// Parse every [Page N] mention in the text and return 0-based indices.
    static func extractCitedPages(from text: String) -> [Int] {
        let pattern = #"\[Page (\d+)\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range)
            .compactMap { match -> Int? in
                guard let r = Range(match.range(at: 1), in: text),
                      let n = Int(text[r]) else { return nil }
                return n - 1   // 1-based in text → 0-based for PDFKit
            }
            .sorted()
            // deduplicate while preserving order
            .reduce(into: [Int]()) { result, page in
                if result.last != page { result.append(page) }
            }
    }
}
