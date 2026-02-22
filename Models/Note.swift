import Foundation
import SwiftData

@Model
final class Note {
    var id: UUID = UUID()
    var content: String = ""
    var createdAt: Date = Date()
    var highlightID: UUID? = nil   // nil → freeform paper note
    var paper: Paper? = nil

    init(content: String, paper: Paper, highlightID: UUID? = nil) {
        self.id = UUID()
        self.content = content
        self.createdAt = Date()
        self.highlightID = highlightID
        self.paper = paper
    }
}
